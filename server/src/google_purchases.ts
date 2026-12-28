// Wspólna część zakupów z Google Play (ADR 0033, ADR 0034): pytanie do Google, tabela zakupów Nakamy i zapis,
// do czego token już posłużył. Zasady produktów są w purchases.ts i group_places.ts.
import { SYSTEM_USER_ID } from './ranking';

/** Stała, nie od klienta: token z innej aplikacji Google odrzuci. */
const PACKAGE_NAME = 'com.papersquare.paper_square_fighters';
/** Właściciel: system, klucz: skrót tokenu. Jeden wiersz na zakup, bez względu na produkt. */
const PURCHASE_COLLECTION = 'purchases';
export const WRITE_RETRIES = 3;

/** Każda próba to zapytanie do Google, a limit zapytań jest wspólny dla całej gry. */
const CLAIMS_MAX = 10;
const CLAIMS_WINDOW_S = 60;

/**
 * unavailable: serwer bez kluczy Google; invalid: Google nie zna takiego zakupu albo ma on kilka sztuk; pending: gracz jeszcze nie zapłacił;
 * refunded: pieniądze wróciły; later: chwilowy błąd, klient ponowi i nie potwierdza zakupu w sklepie.
 * „Bez reklam”: in_use: korzysta inny profil, a gracz nie prosił o przeniesienie.
 * Miejsca w grupie: not_found: grupy nie ma albo gracz w niej nie jest; limit: grupa nie zmieści pakietu;
 * used: ten zakup dodał już miejsca, być może innej grupie.
 */
export type PurchaseError =
  'unavailable' | 'invalid' | 'pending' | 'refunded' | 'later' | 'in_use' | 'not_found' | 'limit' | 'used';

/** To, co z odpowiedzi Google trafia do tabeli zakupów: czas zakupu (s) i środowisko. */
interface Bought {
  purchaseTime: number;
  environment: nkruntime.ValidatedPurchaseEnvironment;
}

export interface Versioned<T> {
  value: T;
  version: string;
}

/** Wiersz zakupu o skrócie [hash]; [fresh] = token, którego serwer jeszcze nie zna. */
export function readPurchase<T>(nk: nkruntime.Nakama, hash: string, fresh: T): Versioned<T> {
  const row = nk.storageRead([{ collection: PURCHASE_COLLECTION, key: hash, userId: SYSTEM_USER_ID }])[0];
  return row ? { value: row.value as unknown as T, version: row.version } : { value: fresh, version: '*' };
}

export function purchaseWrite(hash: string, value: { [k: string]: unknown }, version: string): nkruntime.StorageWriteRequest {
  return {
    collection: PURCHASE_COLLECTION, key: hash, userId: SYSTEM_USER_ID, value, version, permissionRead: 0, permissionWrite: 0,
  };
}

/** Odczyt i zapis od nowa po konflikcie wersji. Rzuca ostatni błąd, gdy się nie uda. */
export function withRetries<T>(attempt: () => T): T {
  for (let i = 0; ; i++) {
    try {
      return attempt();
    } catch (e) {
      if (i >= WRITE_RETRIES) throw e;
    }
  }
}

/** Pyta Google o zakup [product], najwyżej kilka razy na minutę na gracza. */
export function askGoogle(
  nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, product: string, token: string,
): Bought | { error: PurchaseError } {
  if (!allowClaim(nk, userId)) return { error: 'later' };
  try {
    const receipt = JSON.stringify({ packageName: PACKAGE_NAME, productId: product, purchaseToken: token, purchaseState: 0 });
    const validated = nk.purchaseValidateGoogle(userId, receipt, false).validatedPurchases![0];
    // Nakama 3.43 sprawdza purchaseState tylko z danych od klienta. Prawdziwy stan jest w odpowiedzi Google:
    // 0 = kupione, 1 = anulowane, 2 = czeka na zapłatę.
    const google = JSON.parse(validated.providerResponse);
    if (google.purchaseState === 2) return { error: 'pending' };
    if (google.purchaseState !== 0 || (google.productId ?? product) !== product) return { error: 'invalid' };
    if (google.quantity > 1) return { error: 'invalid' }; // zakup daje zawsze jedną sztukę, a niepotwierdzony Google zwróci
    // Gra nie wysyła tych pól. Z podrobionym identyfikatorem Nakama pominęłaby zwrot i zakup zostałby za darmo.
    if (google.obfuscatedExternalAccountId || google.obfuscatedExternalProfileId) return { error: 'invalid' };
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
export function storePurchase(
  nk: nkruntime.Nakama, userId: string, product: string, hash: string, token: string, bought: Bought,
): void {
  const stored = nk.purchasesStore([
    { userId, transactionId: token, productId: product, store: 'GOOGLE_PLAY_STORE', ...bought },
  ])[0];
  if (stored.userId === userId) return;
  // Po skrócie, bo parametry nieudanego zapytania Nakama wypisuje w logu.
  nk.sqlExec("UPDATE purchase SET user_id = $1 WHERE encode(sha256(convert_to(transaction_id, 'UTF8')), 'hex') = $2", [userId, hash]);
}
