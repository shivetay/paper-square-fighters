// Hall of Fame (ADR 0024): najlepsi gracze zakończonych lat, osobno dla trybów. Zapisuje tylko serwer, przy
// rocznym zerowaniu tablic. Wpis należy do gracza, więc Nakama kasuje go razem z kontem.
import { LEADERBOARDS, Mode, MODES, SYSTEM_USER_ID } from './ranking';

/** Wpisy graczy: klucz `<tryb>_<rok>`, wartość {mode, year, place, points, wins}. */
export const HALL_COLLECTION = 'hall_of_fame';
/** Znacznik zapisanego roku (właściciel: system), żeby rok nie zapisał się drugi raz po usunięciu konta mistrza. */
export const HALL_YEARS_COLLECTION = 'hall_of_fame_years';
/** Ile miejsc roku zapisujemy; ekran pokazuje tylko pierwsze. */
export const HALL_PLACES = 10;
const PAGE = 100;

interface HallEntry {
  mode: Mode;
  year: number;
  place: number;
  points: number;
  wins: number;
}

export interface Champion {
  year: number;
  nick: string;
  mine: boolean;
}

/** Ostatnie zerowanie tablic przed [now] w sekundach od epoki: 31.12 o 23:00 UTC, jak RESET_SCHEDULE. */
export function lastReset(now: number): number {
  const year = new Date(now).getUTCFullYear();
  const reset = Date.UTC(year, 11, 31, 23);
  return (reset <= now ? reset : Date.UTC(year - 1, 11, 31, 23)) / 1000;
}

/**
 * Zapisuje najlepszych roku zakończonego zerowaniem [reset] (sekundy od epoki). Kolejne wywołania dla tego samego
 * roku nic nie zmieniają. Nie rzuca wyjątku: błąd trafia do logu, a następny start serwera próbuje ponownie.
 */
export function archiveYear(nk: nkruntime.Nakama, logger: nkruntime.Logger, mode: Mode, reset: number): void {
  const year = new Date(reset * 1000).getUTCFullYear(); // zerowanie wypada jeszcze w starym roku UTC
  const key = `${mode}_${year}`;
  try {
    if (nk.storageRead([{ collection: HALL_YEARS_COLLECTION, key, userId: SYSTEM_USER_ID }]).length > 0) return;
    // Rekordy sprzed zerowania zostają w bazie pod czasem wygaśnięcia równym chwili zerowania.
    const records = nk.leaderboardRecordsList(LEADERBOARDS[mode], [], HALL_PLACES, undefined, reset).records ?? [];
    if (records.length === 0) return;
    const alive = nk.usersGetId(records.map((r) => r.ownerId)).map((u) => u.userId);
    const writes: nkruntime.StorageWriteRequest[] = [{
      collection: HALL_YEARS_COLLECTION,
      key,
      userId: SYSTEM_USER_ID,
      value: { reset },
      version: '*',
      permissionRead: 0,
      permissionWrite: 0,
    }];
    records.forEach((r, i) => {
      if (alive.indexOf(r.ownerId) < 0) return;
      const value: HallEntry = { mode, year, place: i + 1, points: r.score, wins: r.subscore };
      writes.push({ collection: HALL_COLLECTION, key, userId: r.ownerId, value, permissionRead: 0, permissionWrite: 0 });
    });
    nk.storageWrite(writes); // jedna transakcja: rok zapisuje się cały albo wcale
    logger.info(`Hall of Fame: zapisany rok ${year}, tryb ${mode}`);
  } catch (e) {
    logger.error(`Hall of Fame: zapis roku ${year}, tryb ${mode}, nieudany`);
  }
}

/** Hook Nakamy: tablica właśnie się wyzerowała. */
export function onLeaderboardReset(
  _c: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama, board: nkruntime.Leaderboard, reset: number,
): void {
  const mode = MODES.find((m) => LEADERBOARDS[m] === board.id);
  if (mode) archiveYear(nk, logger, mode, reset);
}

/** Start serwera: nadrabia ostatni rok, gdy serwer nie działał o północy albo zapis się nie udał. */
export function archiveMissedYear(nk: nkruntime.Nakama, logger: nkruntime.Logger, now: number): void {
  for (const mode of MODES) archiveYear(nk, logger, mode, lastReset(now));
}

/** Numery 1 zakończonych lat, od najnowszego: {<tryb>: [{year, nick, mine}]}. Nick jest aktualny, jak w rankingu. */
export function rpcGetHallOfFame(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  if (!ctx.userId) throw Error('wymagane zalogowanie');
  const winners: { userId: string; entry: HallEntry }[] = [];
  let cursor: string | undefined;
  do {
    const page = nk.storageList(undefined, HALL_COLLECTION, PAGE, cursor);
    for (const o of page.objects ?? []) {
      const entry = o.value as HallEntry;
      if (entry.place === 1) winners.push({ userId: o.userId, entry });
    }
    cursor = page.cursor || undefined;
  } while (cursor);
  const ids = winners.map((w) => w.userId).filter((id, i, all) => all.indexOf(id) === i);
  const nicks: { [userId: string]: string } = {};
  if (ids.length > 0) for (const u of nk.usersGetId(ids)) nicks[u.userId] = u.displayName || u.username;
  const out: { [mode: string]: Champion[] } = {};
  for (const mode of MODES) {
    out[mode] = winners
      .filter((w) => w.entry.mode === mode && nicks[w.userId])
      .sort((a, b) => b.entry.year - a.entry.year)
      .map((w) => ({ year: w.entry.year, nick: nicks[w.userId], mine: w.userId === ctx.userId }));
  }
  return JSON.stringify(out);
}
