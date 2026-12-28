// Ranking punktowy (ADR 0011): wygrana 3, remis 1, przegrana i walkower 0.
// Tablice per tryb, zerowane raz w roku. Zapisuje tylko serwer, raz na mecz, w `finish`.

export type Mode = 'moment' | 'frenzy' | 'combo';
export const MODES: Mode[] = ['moment', 'frenzy', 'combo'];
/** Tryb z danych klienta albo parametrów meczu; nieznany to Moment. */
export const parseMode = (raw: unknown): Mode => MODES.find((m) => m === raw) ?? 'moment';
export type MatchKind = 'ranked' | 'group' | 'challenge' | 'bot';

/** Leaderboardy Nakamy dla trybów. */
export const LEADERBOARDS: { [m in Mode]: string } = {
  moment: 'moment_points', frenzy: 'frenzy_points', combo: 'combo_points',
};
/** Zerowanie o północy z 31.12 na 01.01 czasu polskiego (31.12 zawsze CET, UTC+1), pierwszy raz na koniec 2027 (ADR 0035). */
export const RESET_SCHEDULE = '0 23 31 12 * 2027-2099';

/**
 * Tworzy tablice trybów: zapis tylko z serwera (authoritative), punkty i wygrane (subscore) się sumują,
 * zerowanie raz w roku, miejsca włączone (bez nich Nakama zwraca rank 0 dla własnego rekordu i sąsiadów).
 * Wartości enumów jako tekst: const enum z typów Nakamy nie istnieje w runtime JS.
 * leaderboardCreate nie zmienia istniejącej tablicy: tablicę utworzoną bez miejsc trzeba usunąć ręcznie,
 * a harmonogram zmienić w bazie przy zatrzymanej Nakamie (deploy/ranking-2026.sql).
 */
export function createLeaderboards(nk: nkruntime.Nakama, logger: nkruntime.Logger): void {
  for (const id of MODES.map((m) => LEADERBOARDS[m])) {
    try {
      nk.leaderboardCreate(
        id,
        true,
        'descending' as nkruntime.SortOrder,
        'increment' as nkruntime.Operator,
        RESET_SCHEDULE,
        null,
        true,
      );
    } catch (e) {
      logger.error(`leaderboard ${id}: nie udało się utworzyć`);
    }
  }
}

/** Ta sama para dostaje punkty najwyżej za tyle meczów w oknie kroczącym (osobno w każdej tablicy). */
export const PAIR_LIMIT = 3;
export const PAIR_WINDOW_MS = 24 * 60 * 60 * 1000;
/** Historia par: storage tylko dla serwera (właściciel: użytkownik systemowy). */
export const PAIR_COLLECTION = 'ranking_pairs';
export const SYSTEM_USER_ID = '00000000-0000-0000-0000-000000000000';

/** Rodzaj meczu: ranking globalny daje tylko mecz z matchmakera (dwóch ludzi), ranking grupy tylko mecz w grupie. */
export function matchKind(isPrivate: boolean, vsBot: boolean, inGroup = false): MatchKind {
  if (vsBot) return 'bot';
  if (inGroup) return 'group';
  return isPrivate ? 'challenge' : 'ranked';
}

/** Punkty gracza za mecz. [winnerId] null = remis. Walkower to zwykła przegrana. */
export function pointsFor(userId: string, winnerId: string | null): number {
  if (winnerId === null) return 1;
  return winnerId === userId ? 3 : 0;
}

/** Klucz pary niezależny od kolejności graczy. */
export function pairKey(a: string, b: string): string {
  return a < b ? `${a}_${b}` : `${b}_${a}`;
}

/** Czasy punktowanych meczów pary, które są jeszcze w oknie. */
export function recentPairTimes(times: number[], now: number): number[] {
  return times.filter((t) => now - t < PAIR_WINDOW_MS);
}

/** Czy kolejny mecz pary może dać punkty. */
export function pairAllows(times: number[], now: number, limit = PAIR_LIMIT): boolean {
  return recentPairTimes(times, now).length < limit;
}

export interface RankedPlayer {
  userId: string;
  username: string; // nazwa konta Nakamy, pokazywana na liście
  flagged: boolean; // flaga autoklikera w Szale
}

/** Powód meczu bez punktów mimo wyniku: limit pary albo flaga autoklikera. */
export type PointsBlock = 'pair_limit' | 'flagged';
export type PointsResult = { [userId: string]: { gained: number; total: number; blocked?: PointsBlock } };

/**
 * Zapisuje punkty meczu rankingowego i zwraca pole `points` do RESULT.
 * Nigdy nie rzuca wyjątku: przy błędzie loguje (bez danych gracza) i zwraca null.
 * Konto usunięte w trakcie meczu nic nie zapisuje; rywal dostaje swoje punkty.
 */
export function awardRankedPoints(
  nk: nkruntime.Nakama,
  logger: nkruntime.Logger,
  matchId: string,
  mode: Mode,
  players: RankedPlayer[],
  winnerId: string | null,
  now: number,
): PointsResult | null {
  const board = LEADERBOARDS[mode];
  try {
    const existing = existingPlayers(nk, players);
    let blocked: PointsBlock | undefined;
    if (players.some((p) => p.flagged)) {
      blocked = 'flagged';
      logger.warn(`Ranking: mecz ${matchId} bez punktów, flaga autoklikera do przeglądu`);
    } else if (existing.length === players.length && !claimPairSlot(nk, `${mode}_${pairKey(players[0].userId, players[1].userId)}`, now)) {
      blocked = 'pair_limit';
    }
    const scoring = blocked === undefined;
    const out: PointsResult = {};
    for (const p of existing) {
      const gained = scoring ? pointsFor(p.userId, winnerId) : 0;
      // Bez zapisu przy 0 punktów: zapis odświeżyłby czas rekordu, a przy równych punktach
      // i wygranych wyżej stoi ten, kto pierwszy doszedł do wyniku.
      const total = gained > 0
        ? nk.leaderboardRecordWrite(board, p.userId, p.username, gained, winnerId === p.userId ? 1 : 0).score
        : currentScore(nk, board, p.userId);
      out[p.userId] = blocked ? { gained, total, blocked } : { gained, total };
    }
    return out;
  } catch (e) {
    logger.error(`Ranking: zapis punktów meczu ${matchId} nieudany`);
    return null;
  } finally {
    forgetDeletedPlayers(nk, logger, matchId, players);
  }
}

function existingPlayers(nk: nkruntime.Nakama, players: RankedPlayer[]): RankedPlayer[] {
  const users = nk.usersGetId(players.map((p) => p.userId));
  return players.filter((p) => users.some((u) => u.userId === p.userId));
}

/**
 * Konto mogło zniknąć już po sprawdzeniu, a przed zapisem punktów. Drugą stronę wyścigu (konto znika
 * po tym sprawdzeniu) domyka rpcDeleteAccount, które czyści ranking jeszcze raz po usunięciu konta.
 */
export function forgetDeletedPlayers(nk: nkruntime.Nakama, logger: nkruntime.Logger, matchId: string, players: RankedPlayer[]) {
  try {
    const existing = existingPlayers(nk, players);
    for (const p of players) if (existing.indexOf(p) < 0) deleteRankingData(nk, p.userId);
  } catch (e) {
    logger.error(`Ranking: sprzątanie po usuniętym koncie w meczu ${matchId} nieudane`);
  }
}

/** Kasuje rekordy tablic gracza i historię jego par (właściciel: system, klucz z userId obu graczy). */
export function deleteRankingData(nk: nkruntime.Nakama, userId: string): void {
  nk.sqlExec('DELETE FROM storage WHERE collection = $1 AND user_id = $2 AND key LIKE $3', [
    PAIR_COLLECTION, SYSTEM_USER_ID, `%${userId}%`,
  ]);
  for (const mode of MODES) nk.leaderboardRecordDelete(LEADERBOARDS[mode], userId);
}

/** Rezerwuje punktowany mecz pary w oknie. false, gdy limit wyczerpany. */
export function claimPairSlot(nk: nkruntime.Nakama, key: string, now: number, limit = PAIR_LIMIT): boolean {
  const read = nk.storageRead([{ collection: PAIR_COLLECTION, key, userId: SYSTEM_USER_ID }]);
  const obj = read[0];
  const times: number[] = Array.isArray(obj?.value?.times) ? obj.value.times : [];
  if (!pairAllows(times, now, limit)) return false;
  // Wersja chroni przed podwójnym zapisem równoległych meczów tej samej pary (konflikt = wyjątek).
  nk.storageWrite([{
    collection: PAIR_COLLECTION,
    key,
    userId: undefined,
    value: { times: recentPairTimes(times, now).concat(now) },
    version: obj ? obj.version : '*',
    permissionRead: 0,
    permissionWrite: 0,
  }]);
  return true;
}

function currentScore(nk: nkruntime.Nakama, board: string, userId: string): number {
  const list = nk.leaderboardRecordsList(board, [userId], 1);
  const own = (list.ownerRecords ?? []).find((r) => r.ownerId === userId);
  return own ? own.score : 0;
}
