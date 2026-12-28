// Miejsca w grupie (ADR 0034): 10 na start i stałe pakiety po 6 z Google Play. Pakiet może kupić każdy członek,
// a należy do grupy: zostaje po odejściu kupującego i znika razem z grupą. Prawdą o pakietach jest storage;
// maxCount w Nakamie to osobny zapis, który refreshLimit wyrównuje przy odczycie grupy i przed każdym wejściem.
import { currentMembers } from './group_ranking';
import { askGoogle, PurchaseError, purchaseWrite, readPurchase, storePurchase, Versioned, withRetries, WRITE_RETRIES } from './google_purchases';
import { SYSTEM_USER_ID } from './ranking';

export const PLACES_PRODUCT = 'group_places_6';
export const GROUP_PLACES = 10;
const PACK_PLACES = 6;
/** Lista członków i tabela pobierają do 100 osób. */
const GROUP_PLACES_MAX = 100;

/**
 * Konto, na które Nakama zapisuje zakupy grup. Kupujący i każdy członek mogą usunąć swoje, a zwrot zakupu bez konta
 * Nakama pomija. Logowanie własnym identyfikatorem jest zablokowane, a kropki nie ma w żadnym nicku.
 */
const PURCHASES_ACCOUNT = 'system.group_places';

/** Właściciel: system, klucz: grupa. Skróty tokenów pakietów, bez kupujących; znika razem z grupą. */
const PLACES_COLLECTION = 'group_places';

/** Grupa, która dostała pakiet (zostaje także po jej skasowaniu, więc token działa raz), i czy pieniądze wróciły. */
interface PlacesPurchase {
  groupId: string | null; // null = zwrot przyszedł przed zgłoszeniem albo grupa zniknęła w jego trakcie
  refunded: boolean;
  userId?: unknown; // tylko w wierszu „Bez reklam”: ten token nie da miejsc
}

type PlacesAnswer = { limit: number } | { error: PurchaseError };

const readToken = (nk: nkruntime.Nakama, hash: string) => readPurchase<PlacesPurchase>(nk, hash, { groupId: null, refunded: false });

function readPacks(nk: nkruntime.Nakama, groupId: string): Versioned<string[]> {
  const row = nk.storageRead([{ collection: PLACES_COLLECTION, key: groupId, userId: SYSTEM_USER_ID }])[0];
  return row ? { value: row.value.packs as string[], version: row.version } : { value: [], version: '*' };
}

function packsWrite(groupId: string, packs: string[], version: string): nkruntime.StorageWriteRequest {
  return {
    collection: PLACES_COLLECTION, key: groupId, userId: undefined, value: { packs }, version, permissionRead: 0, permissionWrite: 0,
  };
}

const limitWith = (packs: number) => GROUP_PLACES + packs * PACK_PLACES;

/**
 * Limit miejsc grupy z jej pakietów. Gdy Nakama ma inny (przerwany zapis, zwrot), poprawia go. Baza nie przyjmie
 * limitu mniejszego niż liczba członków, więc po zwrocie Nakama ma tyle miejsc, ilu ich zostało, a nowych graczy
 * zatrzymuje porównanie z limitem zwróconym stąd.
 */
export function refreshLimit(nk: nkruntime.Nakama, group: nkruntime.Group): number {
  let current: nkruntime.Group | undefined = group;
  for (let failed = 0; ;) {
    const limit = limitWith(readPacks(nk, group.id).value.length);
    const saved = Math.max(limit, current?.edgeCount ?? 0);
    if (!current || current.maxCount === saved) return limit;
    try {
      // Sam limit: null i brak metadanych zostawiają resztę pól grupy bez zmian.
      nk.groupUpdate(group.id, null, null, null, null, null, null, null, null, saved);
    } catch (e) {
      if (++failed > WRITE_RETRIES) throw e; // ktoś mógł właśnie wejść albo skasować grupę
    }
    current = nk.groupsGetId([group.id])[0]; // pakiety i członkowie mogli się zmienić przed tym zapisem
  }
}

export function deletePlaces(nk: nkruntime.Nakama, groupId: string): void {
  nk.storageDelete([{ collection: PLACES_COLLECTION, key: groupId, userId: SYSTEM_USER_ID }]);
}

/** Limit po zmianie pakietów; null = grupy już nie ma. Skasowana w trakcie nie zostawia po sobie pakietów. */
function afterChange(nk: nkruntime.Nakama, groupId: string): number | null {
  const group = nk.groupsGetId([groupId])[0];
  if (group) return refreshLimit(nk, group);
  deletePlaces(nk, groupId);
  return null;
}

/**
 * Grupa zniknęła w trakcie zgłoszenia, które dopiero zapisało jej pakiet: token znów jest wolny. Wolno to zrobić tylko
 * w tym zgłoszeniu, bo pakiet używany wcześniej znika razem z grupą. Identyfikator grupy nie wraca, więc jeden token
 * nigdy nie daje miejsc dwóm istniejącym grupom.
 */
function release(nk: nkruntime.Nakama, hash: string, groupId: string): { error: PurchaseError } {
  return withRetries(() => {
    const { value, version } = readToken(nk, hash);
    if (value.refunded) return { error: 'refunded' };
    if (value.groupId === groupId) nk.storageWrite([purchaseWrite(hash, { groupId: null, refunded: false }, version)]);
    return { error: 'not_found' };
  });
}

/** Odpowiedź, gdy token już do czegoś posłużył; null = jest nowy. */
function settled(nk: nkruntime.Nakama, userId: string, groupId: string, purchase: PlacesPurchase): PlacesAnswer | null {
  if (purchase.refunded) return { error: 'refunded' };
  if (purchase.userId !== undefined) return { error: 'invalid' };
  if (!purchase.groupId) return null;
  if (purchase.groupId !== groupId || currentMembers(nk, groupId).indexOf(userId) < 0) return { error: 'used' };
  const limit = afterChange(nk, groupId);
  return limit === null ? { error: 'used' } : { limit };
}

/** Dlaczego gracz nie może dodać tej grupie pakietu; null = może. */
function obstacle(nk: nkruntime.Nakama, userId: string, groupId: string, packs: string[]): { error: PurchaseError } | null {
  if (currentMembers(nk, groupId).indexOf(userId) < 0) return { error: 'not_found' };
  return limitWith(packs.length + 1) > GROUP_PLACES_MAX ? { error: 'limit' } : null;
}

/** Zgłoszenie pakietu dla grupy [groupId] (UUID). Zwraca nowy limit miejsc albo powód odmowy. */
export function claimPlaces(
  nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, token: string, groupId: string,
): PlacesAnswer {
  const hash = nk.sha256Hash(token);
  const early = settled(nk, userId, groupId, readToken(nk, hash).value) ??
    obstacle(nk, userId, groupId, readPacks(nk, groupId).value);
  if (early) return early;
  const bought = askGoogle(nk, logger, userId, PLACES_PRODUCT, token);
  if ('error' in bought) return bought;
  storePurchase(nk, nk.authenticateCustom(PURCHASES_ACCOUNT, PURCHASES_ACCOUNT).userId, PLACES_PRODUCT, hash, token, bought);
  // Wersje obu wierszy pilnują dwóch zgłoszeń naraz: tego samego tokenu i różnych tokenów przy ostatnim wolnym pakiecie.
  const refused = withRetries(() => {
    const purchase = readToken(nk, hash);
    const packs = readPacks(nk, groupId);
    const answer = settled(nk, userId, groupId, purchase.value) ?? obstacle(nk, userId, groupId, packs.value);
    if (answer) return answer;
    nk.storageWrite([
      purchaseWrite(hash, { groupId, refunded: false }, purchase.version),
      packsWrite(groupId, packs.value.concat(hash), packs.version),
    ]);
    return null;
  });
  if (refused) return refused;
  const limit = afterChange(nk, groupId);
  if (limit === null) return release(nk, hash, groupId);
  logger.info('Zakup miejsc przypisany do grupy');
  return { limit };
}

/** Zwrot pieniędzy: grupa traci ten pakiet, a obecni członkowie zostają. Powtórzony tylko wyrównuje limit w Nakamie. */
export function refundPlaces(nk: nkruntime.Nakama, logger: nkruntime.Logger, hash: string): void {
  const groupId = withRetries(() => {
    const purchase = readToken(nk, hash);
    const id = purchase.value.groupId;
    if (purchase.value.refunded) return id;
    const writes = [purchaseWrite(hash, { groupId: id, refunded: true }, purchase.version)];
    const packs = id ? readPacks(nk, id) : null;
    // Skasowana grupa nie ma już pakietów.
    if (id && packs && packs.value.indexOf(hash) >= 0) {
      writes.push(packsWrite(id, packs.value.filter((h) => h !== hash), packs.version));
    }
    nk.storageWrite(writes);
    return id;
  });
  if (groupId) afterChange(nk, groupId);
  logger.info('Zakup miejsc w grupie zwrócony');
}
