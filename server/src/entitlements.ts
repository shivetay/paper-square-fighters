// Z których zakupów na koncie Google Play korzysta gracz (ADR 0033, ADR 0036). Zapisuje to tylko purchases.ts, a czyta
// też cosmetics.ts. Osobny wiersz na produkt: skróty tokenów, bez nich gracz produktu nie ma.
import { Versioned } from './google_purchases';

/** Storage gracza (znika razem z kontem), bez odczytu i zapisu dla klienta. Klucz: produkt. */
const COLLECTION = 'entitlements';

export const entitlementKey = (userId: string, product: string): nkruntime.StorageReadRequest =>
  ({ collection: COLLECTION, key: product, userId });

/** Skróty tokenów zakupów [product], z których korzysta gracz. */
export function readEntitlement(nk: nkruntime.Nakama, userId: string, product: string): Versioned<string[]> {
  const row = nk.storageRead([entitlementKey(userId, product)])[0];
  return row ? { value: row.value.purchases as string[], version: row.version } : { value: [], version: '*' };
}

export function entitlementWrite(
  userId: string, product: string, purchases: string[], version: string,
): nkruntime.StorageWriteRequest {
  return {
    collection: COLLECTION, key: product, userId, value: { purchases }, version, permissionRead: 0, permissionWrite: 0,
  };
}

/** Produkty, które gracz ma, z wierszy odczytanych po [entitlementKey]; inne wiersze pomija. */
export function activeProducts(rows: nkruntime.StorageObject[]): string[] {
  return rows.filter((r) => r.collection === COLLECTION && r.value.purchases.length > 0).map((r) => r.key);
}
