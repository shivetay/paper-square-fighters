// Zgłaszanie i zwroty zakupów z Google Play oraz zakup „Bez reklam” (ADR 0033). Każdy zakup potwierdza Google,
// a uprawnienie zapisuje tylko serwer. „Bez reklam” należy do konta Google Play, a korzysta z niego jeden profil naraz.
import { askGoogle, PurchaseError, purchaseWrite, readPurchase, storePurchase, Versioned, withRetries } from './google_purchases';
import { claimPlaces, PLACES_PRODUCT, refundPlaces } from './group_places';
import { requireUser, UUID_PATTERN } from './profile';

const PRODUCT = 'remove_ads';
/** Token trafia do adresu zapytania Nakamy do Google, więc tylko bezpieczne znaki. Baza mieści 512. */
const TOKEN_PATTERN = /^[\w-][\w.-]{15,511}$/;

/** Storage gracza (znika razem z kontem): zakupy, z których korzysta. */
const ENTITLEMENT_COLLECTION = 'entitlements';

/** Kto korzysta z „Bez reklam” i czy pieniądze wróciły. */
interface Purchase {
  userId: string | null; // null = nikt nie korzysta
  refunded: boolean;
  groupId?: unknown; // tylko w wierszu miejsc w grupie: ten token nie wyłącza reklam
}

const FRESH: Purchase = { userId: null, refunded: false };

const refuse = (error: PurchaseError) => JSON.stringify({ error });

/** Flagę ustawia razem z kluczami deploy/compose.yml. */
function purchasesEnabled(ctx: nkruntime.Context): boolean {
  return ctx.env?.GOOGLE_PURCHASES === 'on';
}

/** Skróty tokenów zakupów, z których korzysta gracz. */
function readOwned(nk: nkruntime.Nakama, userId: string): Versioned<string[]> {
  const row = nk.storageRead([{ collection: ENTITLEMENT_COLLECTION, key: PRODUCT, userId }])[0];
  return row ? { value: row.value.purchases as string[], version: row.version } : { value: [], version: '*' };
}

function ownedWrite(userId: string, purchases: string[], version: string): nkruntime.StorageWriteRequest {
  return {
    collection: ENTITLEMENT_COLLECTION, key: PRODUCT, userId, value: { purchases }, version, permissionRead: 0, permissionWrite: 0,
  };
}

/** Kto naprawdę korzysta z zakupu. Profil usunięty w trakcie zapisu nie ma już swojego wpisu, więc nie blokuje. */
function currentHolder(nk: nkruntime.Nakama, hash: string, purchase: Purchase): { userId: string; owned: Versioned<string[]> } | null {
  if (!purchase.userId) return null;
  const owned = readOwned(nk, purchase.userId);
  return owned.value.indexOf(hash) >= 0 ? { userId: purchase.userId, owned } : null;
}

/** Przypisuje zakup graczowi i zabiera go poprzedniemu w jednej transakcji. Wersje pilnują dwóch żądań naraz. */
function assign(nk: nkruntime.Nakama, userId: string, hash: string, restore: boolean): PurchaseError | null {
  const purchase = readPurchase(nk, hash, FRESH);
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

/** Stan zakupów gracza: {available, removeAds}. available = serwer może przyjąć zakup. */
export function rpcGetPurchases(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const userId = requireUser(ctx);
  return JSON.stringify({ available: purchasesEnabled(ctx), removeAds: readOwned(nk, userId).value.length > 0 });
}

/**
 * Zgłoszenie zakupu. payload: {"product": "remove_ads", "token", "restore"?: boolean}, gdzie restore = gracz sam poprosił
 * o przeniesienie zakupu na ten profil, albo {"product": "group_places_6", "token", "groupId"}.
 * Zwraca {removeAds: true}, {limit} albo {error}.
 */
export function rpcClaimPurchase(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  if (!purchasesEnabled(ctx)) return refuse('unavailable');
  let body: { product?: unknown; token?: unknown; restore?: unknown; groupId?: unknown } | null = null;
  try {
    body = JSON.parse(payload);
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  const token = body?.token;
  if (!body || typeof token !== 'string' || !TOKEN_PATTERN.test(token)) return refuse('invalid');
  try {
    if (body.product === PRODUCT) return claimRemoveAds(nk, logger, userId, token, body.restore === true);
    const groupId = body.groupId;
    if (body.product === PLACES_PRODUCT && typeof groupId === 'string' && UUID_PATTERN.test(groupId)) {
      return JSON.stringify(claimPlaces(nk, logger, userId, token, groupId));
    }
  } catch (e) {
    logger.error('Zakup: zapis nieudany');
    return refuse('later');
  }
  return refuse('invalid');
}

function claimRemoveAds(nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, token: string, restore: boolean): string {
  const hash = nk.sha256Hash(token);
  const granted = JSON.stringify({ removeAds: true });
  const known = readPurchase(nk, hash, FRESH).value;
  if (known.refunded) return refuse('refunded');
  if (known.groupId !== undefined) return refuse('invalid');
  if (known.userId === userId && readOwned(nk, userId).value.indexOf(hash) >= 0) return granted;
  const bought = askGoogle(nk, logger, userId, PRODUCT, token);
  if ('error' in bought) return refuse(bought.error);
  if (!restore && currentHolder(nk, hash, known)) return refuse('in_use');
  storePurchase(nk, userId, PRODUCT, hash, token, bought);
  const error = withRetries(() => assign(nk, userId, hash, restore));
  if (error) return refuse(error);
  logger.info('Zakup „Bez reklam” przypisany do profilu');
  return granted;
}

/** Zwrot pieniędzy: zabiera „Bez reklam” temu, kto teraz korzysta, a pakiet miejsc grupie. Po wyjątku Google ponawia powiadomienie. */
export function onGooglePurchaseNotification(
  _ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
  purchase: nkruntime.ValidatedPurchase, _payload: string, type: nkruntime.IAPNotificationType,
): void {
  if (type !== 'REFUNDED') return;
  const hash = nk.sha256Hash(purchase.transactionId);
  if (purchase.productId === PLACES_PRODUCT) return refundPlaces(nk, logger, hash);
  if (purchase.productId !== PRODUCT) return;
  withRetries(() => {
    const stored = readPurchase(nk, hash, FRESH);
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
      writes.push(purchaseWrite(hash, { userId: null, refunded: false }, readPurchase(nk, hash, FRESH).version));
    }
    nk.storageWrite(writes);
  });
}
