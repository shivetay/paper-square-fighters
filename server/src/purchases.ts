// Zakup „Bez reklam” z Google Play (ADR 0033). Każdy zakup potwierdza Google, a uprawnienie zapisuje tylko serwer.
// Zakup należy do konta Google Play, a korzysta z niego jeden profil naraz.
import { requireUser } from './profile';

const PRODUCT = 'remove_ads';
/** Stała, nie od klienta: token z innej aplikacji Google odrzuci. */
const PACKAGE_NAME = 'com.papersquare.paper_square_fighters';
/** Token trafia do adresu zapytania Nakamy do Google, więc tylko bezpieczne znaki. Baza mieści 512. */
const TOKEN_PATTERN = /^[\w-][\w.-]{15,511}$/;

/** Właściciel: system, klucz: skrót tokenu. Kto korzysta z zakupu i czy pieniądze wróciły. */
const PURCHASE_COLLECTION = 'purchases';
/** Storage gracza (znika razem z kontem): zakupy, z których korzysta. */
const ENTITLEMENT_COLLECTION = 'entitlements';
const SYSTEM_USER_ID = '00000000-0000-0000-0000-000000000000';
const WRITE_RETRIES = 3;

/** Każda próba to zapytanie do Google, a limit zapytań jest wspólny dla całej gry. */
const CLAIMS_MAX = 10;
const CLAIMS_WINDOW_S = 60;

/**
 * unavailable: serwer bez kluczy Google; invalid: Google nie zna takiego zakupu; pending: gracz jeszcze nie zapłacił;
 * refunded: pieniądze wróciły; in_use: korzysta inny profil, a gracz nie prosił o przeniesienie; later: chwilowy błąd,
 * klient ponowi i nie potwierdza zakupu w sklepie.
 */
type PurchaseError = 'unavailable' | 'invalid' | 'pending' | 'refunded' | 'in_use' | 'later';

interface Purchase {
  userId: string | null; // null = nikt nie korzysta
  refunded: boolean;
}

interface Versioned<T> {
  value: T;
  version: string;
}

const refuse = (error: PurchaseError) => JSON.stringify({ error });

/** Flagę ustawia razem z kluczami deploy/compose.yml. */
function purchasesEnabled(ctx: nkruntime.Context): boolean {
  return ctx.env?.GOOGLE_PURCHASES === 'on';
}

function readPurchase(nk: nkruntime.Nakama, hash: string): Versioned<Purchase> {
  const row = nk.storageRead([{ collection: PURCHASE_COLLECTION, key: hash, userId: SYSTEM_USER_ID }])[0];
  return row ? { value: row.value as Purchase, version: row.version } : { value: { userId: null, refunded: false }, version: '*' };
}

/** Skróty tokenów zakupów, z których korzysta gracz. */
function readOwned(nk: nkruntime.Nakama, userId: string): Versioned<string[]> {
  const row = nk.storageRead([{ collection: ENTITLEMENT_COLLECTION, key: PRODUCT, userId }])[0];
  return row ? { value: row.value.purchases as string[], version: row.version } : { value: [], version: '*' };
}

function purchaseWrite(hash: string, value: Purchase, version: string): nkruntime.StorageWriteRequest {
  return {
    collection: PURCHASE_COLLECTION, key: hash, userId: undefined, value, version, permissionRead: 0, permissionWrite: 0,
  };
}

function ownedWrite(userId: string, purchases: string[], version: string): nkruntime.StorageWriteRequest {
  return {
    collection: ENTITLEMENT_COLLECTION, key: PRODUCT, userId, value: { purchases }, version, permissionRead: 0, permissionWrite: 0,
  };
}

/** Odczyt i zapis od nowa po konflikcie wersji. Rzuca ostatni błąd, gdy się nie uda. */
function withRetries<T>(attempt: () => T): T {
  for (let i = 0; ; i++) {
    try {
      return attempt();
    } catch (e) {
      if (i >= WRITE_RETRIES) throw e;
    }
  }
}

/** Kto naprawdę korzysta z zakupu. Profil usunięty w trakcie zapisu nie ma już swojego wpisu, więc nie blokuje. */
function currentHolder(nk: nkruntime.Nakama, hash: string, purchase: Purchase): { userId: string; owned: Versioned<string[]> } | null {
  if (!purchase.userId) return null;
  const owned = readOwned(nk, purchase.userId);
  return owned.value.indexOf(hash) >= 0 ? { userId: purchase.userId, owned } : null;
}

/** Przypisuje zakup graczowi i zabiera go poprzedniemu w jednej transakcji. Wersje pilnują dwóch żądań naraz. */
function assign(nk: nkruntime.Nakama, userId: string, hash: string, restore: boolean): PurchaseError | null {
  const purchase = readPurchase(nk, hash);
  if (purchase.value.refunded) return 'refunded';
  const holder = currentHolder(nk, hash, purchase.value);
  if (holder?.userId === userId) return null;
  if (holder && !restore) return 'in_use';
  const mine = readOwned(nk, userId);
  const writes = [
    purchaseWrite(hash, { userId, refunded: false }, purchase.version),
    ownedWrite(userId, mine.value.filter((h) => h !== hash).concat(hash), mine.version),
  ];
  if (holder) writes.push(ownedWrite(holder.userId, holder.owned.value.filter((h) => h !== hash), holder.owned.version));
  nk.storageWrite(writes);
  return null;
}

/** Pyta Google o zakup. Zwraca czas zakupu (s) i środowisko albo powód odmowy. */
function askGoogle(
  nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, token: string,
): { purchaseTime: number; environment: nkruntime.ValidatedPurchaseEnvironment } | { error: PurchaseError } {
  try {
    const receipt = JSON.stringify({ packageName: PACKAGE_NAME, productId: PRODUCT, purchaseToken: token, purchaseState: 0 });
    const validated = nk.purchaseValidateGoogle(userId, receipt, false).validatedPurchases![0];
    // Nakama 3.43 sprawdza purchaseState tylko z danych od klienta. Prawdziwy stan jest w odpowiedzi Google:
    // 0 = kupione, 1 = anulowane, 2 = czeka na zapłatę.
    const google = JSON.parse(validated.providerResponse);
    if (google.purchaseState === 2) return { error: 'pending' };
    if (google.purchaseState !== 0 || (google.productId ?? PRODUCT) !== PRODUCT) return { error: 'invalid' };
    return { purchaseTime: Math.floor(Number(google.purchaseTimeMillis) / 1000), environment: validated.environment };
  } catch (e) {
    // Treść wyjątku może mieć token zakupu, więc do logu idzie tylko kod odpowiedzi.
    const status = /^.*?non-200 response from Google (service|auth), status=(\d+)/.exec(String(e));
    if (status && status[1] === 'service' && /^(400|404|410)$/.test(status[2])) return { error: 'invalid' };
    logger.warn(`Zakup: Google nie potwierdził teraz zakupu (odpowiedź: ${status ? `${status[1]} ${status[2]}` : 'brak'})`);
    return { error: 'later' };
  }
}

function allowClaim(nk: nkruntime.Nakama, userId: string): boolean {
  const key = `claims:${userId}`;
  const claims = Number(nk.localcacheGet(key, 0));
  if (claims >= CLAIMS_MAX) return false;
  nk.localcachePut(key, claims + 1, CLAIMS_WINDOW_S);
  return true;
}

/**
 * Tabela zakupów Nakamy musi wskazywać istniejący profil: zwrot zakupu bez profilu (np. po usunięciu konta kupującego)
 * Nakama pomija i nie woła onGooglePurchaseNotification.
 */
function storePurchase(
  nk: nkruntime.Nakama, userId: string, hash: string, token: string,
  bought: { purchaseTime: number; environment: nkruntime.ValidatedPurchaseEnvironment },
): void {
  const stored = nk.purchasesStore([
    { userId, transactionId: token, productId: PRODUCT, store: 'GOOGLE_PLAY_STORE', ...bought },
  ])[0];
  if (stored.userId === userId) return;
  // Po skrócie, bo parametry nieudanego zapytania Nakama wypisuje w logu.
  nk.sqlExec("UPDATE purchase SET user_id = $1 WHERE encode(sha256(convert_to(transaction_id, 'UTF8')), 'hex') = $2", [userId, hash]);
}

/** Stan zakupów gracza: {available, removeAds}. available = serwer może przyjąć zakup. */
export function rpcGetPurchases(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const userId = requireUser(ctx);
  return JSON.stringify({ available: purchasesEnabled(ctx), removeAds: readOwned(nk, userId).value.length > 0 });
}

/**
 * Zgłoszenie zakupu. payload: {"product": "remove_ads", "token": string, "restore"?: boolean}. restore = gracz sam
 * poprosił o przeniesienie zakupu na ten profil. Zwraca {removeAds: true} albo {error}.
 */
export function rpcClaimPurchase(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  if (!purchasesEnabled(ctx)) return refuse('unavailable');
  let body: { product?: unknown; token?: unknown; restore?: unknown } | null = null;
  try {
    body = JSON.parse(payload);
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  const token = body?.token;
  if (body?.product !== PRODUCT || typeof token !== 'string' || !TOKEN_PATTERN.test(token)) return refuse('invalid');
  const hash = nk.sha256Hash(token);
  const granted = JSON.stringify({ removeAds: true });
  try {
    const known = readPurchase(nk, hash).value;
    if (known.refunded) return refuse('refunded');
    if (known.userId === userId && readOwned(nk, userId).value.indexOf(hash) >= 0) return granted;
    if (!allowClaim(nk, userId)) return refuse('later');
    const bought = askGoogle(nk, logger, userId, token);
    if ('error' in bought) return refuse(bought.error);
    if (body.restore !== true && currentHolder(nk, hash, known)) return refuse('in_use');
    storePurchase(nk, userId, hash, token, bought);
    const error = withRetries(() => assign(nk, userId, hash, body!.restore === true));
    if (error) return refuse(error);
  } catch (e) {
    logger.error('Zakup: zapis nieudany');
    return refuse('later');
  }
  logger.info('Zakup „Bez reklam” przypisany do profilu');
  return granted;
}

/** Zwrot pieniędzy: zabiera uprawnienie temu, kto teraz korzysta. Po wyjątku Google ponawia powiadomienie. */
export function onGooglePurchaseNotification(
  _ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
  purchase: nkruntime.ValidatedPurchase, _payload: string, type: nkruntime.IAPNotificationType,
): void {
  if (type !== 'REFUNDED' || purchase.productId !== PRODUCT) return;
  const hash = nk.sha256Hash(purchase.transactionId);
  withRetries(() => {
    const stored = readPurchase(nk, hash);
    if (stored.value.refunded) return;
    const holder = currentHolder(nk, hash, stored.value);
    const writes = [purchaseWrite(hash, { userId: null, refunded: true }, stored.version)];
    if (holder) writes.push(ownedWrite(holder.userId, holder.owned.value.filter((h) => h !== hash), holder.owned.version));
    nk.storageWrite(writes);
  });
  logger.info('Zakup „Bez reklam” zwrócony, uprawnienie cofnięte');
}

/** Przed usunięciem konta: zakupy gracza zostają bez profilu i można je przywrócić na innym. */
export function releasePurchases(nk: nkruntime.Nakama, userId: string): void {
  withRetries(() => {
    const mine = readOwned(nk, userId);
    if (mine.value.length === 0) return;
    const writes = [ownedWrite(userId, [], mine.version)];
    for (const hash of mine.value) {
      writes.push(purchaseWrite(hash, { userId: null, refunded: false }, readPurchase(nk, hash).version));
    }
    nk.storageWrite(writes);
  });
}
