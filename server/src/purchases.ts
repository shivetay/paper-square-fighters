// Zgłaszanie i zwroty zakupów z Google Play oraz zakupy na stałe: „Bez reklam” (ADR 0033) i pakiety stylistyczne
// (ADR 0036). Każdy zakup potwierdza Google, a uprawnienie zapisuje tylko serwer. Zakup na stałe należy do konta
// Google Play, a korzysta z niego jeden profil naraz. Co jest w pakiecie, wie cosmetics.ts.
import { Changes, packChanges, STYLE_PACKS } from './cosmetics';
import { activeProducts, entitlementKey, entitlementWrite, readEntitlement } from './entitlements';
import { askGoogle, PurchaseError, purchaseWrite, readPurchase, storePurchase, Versioned, withRetries } from './google_purchases';
import { claimPlaces, PLACES_PRODUCT, refundPlaces } from './group_places';
import { requireUser, UUID_PATTERN } from './profile';

const REMOVE_ADS = 'remove_ads';
/** Biała lista zakupów na stałe. Funkcja, bo moduły importują się w kółko i lista pakietów powstaje później. */
const permanentProducts = () => [REMOVE_ADS].concat(Object.keys(STYLE_PACKS));
/** Token trafia do adresu zapytania Nakamy do Google, więc tylko bezpieczne znaki. Baza mieści 512. */
const TOKEN_PATTERN = /^[\w-][\w.-]{15,511}$/;

/** Kto korzysta z zakupu i czy pieniądze wróciły. */
interface Purchase {
  userId: string | null; // null = nikt nie korzysta
  refunded: boolean;
  product?: string; // brak = „Bez reklam” sprzed pakietów
  groupId?: unknown; // tylko w wierszu miejsc w grupie
}

const readRow = (nk: nkruntime.Nakama, hash: string, product: string) =>
  readPurchase<Purchase>(nk, hash, { userId: null, refunded: false, product });

const refuse = (error: PurchaseError) => JSON.stringify({ error });

/** Flagę ustawia razem z kluczami deploy/compose.yml. */
function purchasesEnabled(ctx: nkruntime.Context): boolean {
  return ctx.env?.GOOGLE_PURCHASES === 'on';
}

/** Dlaczego ten token nie da już [product]; null = może dać. */
function spent(purchase: Purchase, product: string): PurchaseError | null {
  if (purchase.refunded) return 'refunded';
  return purchase.groupId !== undefined || (purchase.product ?? REMOVE_ADS) !== product ? 'invalid' : null;
}

/** Kto naprawdę korzysta z zakupu. Profil usunięty w trakcie zapisu nie ma już swojego wpisu, więc nie blokuje. */
function currentHolder(
  nk: nkruntime.Nakama, hash: string, product: string, purchase: Purchase,
): { userId: string; owned: Versioned<string[]> } | null {
  if (!purchase.userId) return null;
  const owned = readEntitlement(nk, purchase.userId, product);
  return owned.value.indexOf(hash) >= 0 ? { userId: purchase.userId, owned } : null;
}

/** Zabiera [holder] zakup o skrócie [hash], razem z awatarem z tego pakietu. */
function takeAway(
  nk: nkruntime.Nakama, hash: string, product: string, holder: { userId: string; owned: Versioned<string[]> },
): Changes {
  const left = holder.owned.value.filter((h) => h !== hash);
  const { accounts, writes } = packChanges(nk, holder.userId, { [product]: left.length > 0 });
  return { accounts, writes: writes.concat(entitlementWrite(holder.userId, product, left, holder.owned.version)) };
}

/** Jedna transakcja: albo zmienia się wszystko, albo nic i próbę można powtórzyć od początku. */
function save(nk: nkruntime.Nakama, changes: Changes[]): void {
  nk.multiUpdate(
    changes.reduce<Changes['accounts']>((all, c) => all.concat(c.accounts), []),
    changes.reduce<Changes['writes']>((all, c) => all.concat(c.writes), []), null, null,
  );
}

/** Przypisuje zakup graczowi i zabiera go poprzedniemu. Wersje pilnują dwóch żądań naraz. */
function assign(nk: nkruntime.Nakama, userId: string, product: string, hash: string, restore: boolean): PurchaseError | null {
  const purchase = readRow(nk, hash, product);
  const error = spent(purchase.value, product);
  if (error) return error;
  const holder = currentHolder(nk, hash, product, purchase.value);
  if (holder?.userId === userId) return null;
  if (holder && !restore) return 'in_use';
  const mine = readEntitlement(nk, userId, product);
  const changes: Changes[] = [packChanges(nk, userId, { [product]: true }), {
    accounts: [],
    writes: [
      purchaseWrite(hash, { userId, refunded: false, product }, purchase.version),
      entitlementWrite(userId, product, mine.value.filter((h) => h !== hash).concat(hash), mine.version),
    ],
  }];
  if (holder) changes.push(takeAway(nk, hash, product, holder));
  save(nk, changes);
  return null;
}

/** Stan zakupów gracza: {available, removeAds, packs}. available = serwer może przyjąć zakup; packs = kupione pakiety. */
export function rpcGetPurchases(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const userId = requireUser(ctx);
  const mine = activeProducts(nk.storageRead(permanentProducts().map((p) => entitlementKey(userId, p))));
  return JSON.stringify({
    available: purchasesEnabled(ctx),
    removeAds: mine.indexOf(REMOVE_ADS) >= 0,
    packs: mine.filter((p) => p !== REMOVE_ADS),
  });
}

/**
 * Zgłoszenie zakupu. payload: {"product": "remove_ads" albo pakiet, "token", "restore"?: boolean}, gdzie restore = gracz sam
 * poprosił o przeniesienie zakupu na ten profil, albo {"product": "group_places_6", "token", "groupId"}.
 * Zwraca {removeAds: true}, {pack: <produkt>}, {limit} albo {error}.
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
    const product = permanentProducts().filter((p) => p === body!.product)[0];
    if (product) return claimPermanent(nk, logger, userId, product, token, body.restore === true);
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

function claimPermanent(
  nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, product: string, token: string, restore: boolean,
): string {
  const hash = nk.sha256Hash(token);
  const granted = JSON.stringify(product === REMOVE_ADS ? { removeAds: true } : { pack: product });
  const known = readRow(nk, hash, product).value;
  const refused = spent(known, product);
  if (refused) return refuse(refused);
  const holder = currentHolder(nk, hash, product, known);
  if (holder?.userId === userId) return granted;
  const bought = askGoogle(nk, logger, userId, product, token);
  if ('error' in bought) return refuse(bought.error);
  if (!restore && holder) return refuse('in_use');
  storePurchase(nk, userId, product, hash, token, bought);
  const error = withRetries(() => assign(nk, userId, product, hash, restore));
  if (error) return refuse(error);
  logger.info(`Zakup ${product} przypisany do profilu`);
  return granted;
}

/** Zwrot pieniędzy: zabiera zakup temu, kto teraz korzysta, a pakiet miejsc grupie. Po wyjątku Google ponawia powiadomienie. */
export function onGooglePurchaseNotification(
  _ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
  purchase: nkruntime.ValidatedPurchase, _payload: string, type: nkruntime.IAPNotificationType,
): void {
  if (type !== 'REFUNDED') return;
  const hash = nk.sha256Hash(purchase.transactionId);
  if (purchase.productId === PLACES_PRODUCT) return refundPlaces(nk, logger, hash);
  const product = purchase.productId;
  if (permanentProducts().indexOf(product) < 0) return;
  withRetries(() => {
    const stored = readRow(nk, hash, product);
    if (stored.value.refunded) return;
    const holder = currentHolder(nk, hash, product, stored.value);
    const changes: Changes[] = [
      { accounts: [], writes: [purchaseWrite(hash, { userId: null, refunded: true, product }, stored.version)] },
    ];
    if (holder) changes.push(takeAway(nk, hash, product, holder));
    save(nk, changes);
  });
  logger.info(`Zakup ${product} zwrócony, uprawnienie cofnięte`);
}

/**
 * Przed usunięciem konta: zakupy gracza zostają bez profilu i można je przywrócić na innym. Awatar z pakietu wraca do
 * darmowego od razu, bo usunięcie konta może się nie udać.
 */
export function releasePurchases(nk: nkruntime.Nakama, userId: string): void {
  withRetries(() => {
    const writes: nkruntime.StorageWriteRequest[] = [];
    const lost: { [product: string]: boolean } = {};
    for (const product of permanentProducts()) {
      const mine = readEntitlement(nk, userId, product);
      if (mine.value.length === 0) continue;
      lost[product] = false;
      writes.push(entitlementWrite(userId, product, [], mine.version));
      for (const hash of mine.value) {
        writes.push(purchaseWrite(hash, { userId: null, refunded: false, product }, readRow(nk, hash, product).version));
      }
    }
    if (writes.length > 0) save(nk, [{ accounts: [], writes }, packChanges(nk, userId, lost)]);
  });
}
