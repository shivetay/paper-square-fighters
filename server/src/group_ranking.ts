// Ranking grupy (ADR 0014): punkty za mecze rozegrane w grupie, osobno dla trybów, od zera co rok.
// Punkty leżą w storage serwera, nie w leaderboardzie: leaderboard czyta każdy, a tabelę grupy tylko jej członkowie.
import { claimPairSlot, forgetDeletedPlayers, Mode, MODES, PAIR_COLLECTION, pairKey, pointsFor, PointsBlock, PointsResult, RankedPlayer, SYSTEM_USER_ID } from './ranking';

/** Ta sama para dostaje punkty najwyżej za tyle meczów na dobę, osobno w każdej grupie i trybie. */
export const GROUP_PAIR_LIMIT = 5;
/** Premia za wygranie turnieju w grupie (ADR 0015). */
export const TOURNAMENT_BONUS = 3;
export const GROUP_POINTS_COLLECTION = 'group_points';
/** Ponowienia zapisu, gdy inny mecz tej grupy kończy się w tej samej chwili. */
const WRITE_RETRIES = 10;

interface Score {
  points: number;
  wins: number;
  at: number; // kiedy gracz doszedł do tego wyniku (ms); przy remisie wyżej stoi wcześniejszy
}

type Scores = { [userId: string]: Score };

export interface GroupStanding {
  userId: string;
  points: number;
  wins: number;
}

const storageKey = (mode: Mode, groupId: string) => `${mode}_${groupId}`;

/** Rok tabeli. Zmienia się o tej samej chwili co zerowanie rankingu globalnego: 31.12 o 23:00 UTC. */
export function rankingYear(now: number): number {
  return new Date(now + 60 * 60 * 1000).getUTCFullYear();
}

function read(nk: nkruntime.Nakama, groupId: string, mode: Mode, now: number): { scores: Scores; version: string } {
  const obj = nk.storageRead([{ collection: GROUP_POINTS_COLLECTION, key: storageKey(mode, groupId), userId: SYSTEM_USER_ID }])[0];
  const scores: Scores = obj && obj.value.year === rankingYear(now) ? obj.value.scores : {};
  return { scores, version: obj ? obj.version : '*' };
}

/** Zmienia tabelę. [change] zwraca nowe wyniki albo null, gdy nie ma czego zapisać. */
function update(nk: nkruntime.Nakama, groupId: string, mode: Mode, now: number, change: (scores: Scores) => Scores | null): Scores {
  for (let i = 0; ; i++) {
    const { scores, version } = read(nk, groupId, mode, now);
    const next = change(scores);
    if (!next) return scores;
    try {
      // Wersja chroni przed zgubieniem punktów, gdy dwa mecze zapisują naraz.
      nk.storageWrite([{
        collection: GROUP_POINTS_COLLECTION,
        key: storageKey(mode, groupId),
        userId: SYSTEM_USER_ID,
        value: { year: rankingYear(now), scores: next },
        version,
        permissionRead: 0,
        permissionWrite: 0,
      }]);
      return next;
    } catch (e) {
      if (i >= WRITE_RETRIES) throw e;
    }
  }
}

/** Identyfikatory członków grupy, według roli i stażu; pusta lista = grupy nie ma. */
export function currentMembers(nk: nkruntime.Nakama, groupId: string): string[] {
  if (nk.groupsGetId([groupId]).length === 0) return [];
  // Stany 0–2 to członkowie, 3 to prośba o wejście.
  return (nk.groupUsersList(groupId, 100).groupUsers ?? []).filter((m) => Number(m.state ?? 0) <= 2).map((m) => m.user.userId);
}

/** Tabela trybu: wszyscy [members], najlepsi na górze. Równe punkty: więcej wygranych, potem kto był pierwszy, potem staż. */
export function groupStandings(nk: nkruntime.Nakama, groupId: string, mode: Mode, members: string[], now: number): GroupStanding[] {
  const { scores } = read(nk, groupId, mode, now);
  const none: Score = { points: 0, wins: 0, at: 0 };
  return members
    .map((userId, seniority) => ({ userId, seniority, ...(scores[userId] ?? none) }))
    .sort((a, b) => b.points - a.points || b.wins - a.wins || a.at - b.at || a.seniority - b.seniority)
    .map(({ userId, points, wins }) => ({ userId, points, wins }));
}

/** Kasuje punkty gracza, który wyszedł albo wchodzi od nowa. Historia par zostaje, żeby powrót nie zerował limitu. */
export function forgetGroupPoints(nk: nkruntime.Nakama, groupId: string, userId: string): void {
  for (const mode of MODES) {
    update(nk, groupId, mode, Date.now(), (scores) => {
      if (!scores[userId]) return null;
      const rest = { ...scores };
      delete rest[userId];
      return rest;
    });
  }
}

/** Kasuje wszystko o rankingu skasowanej grupy. */
export function deleteGroupRanking(nk: nkruntime.Nakama, groupId: string): void {
  nk.storageDelete(MODES.map((mode) => ({ collection: GROUP_POINTS_COLLECTION, key: storageKey(mode, groupId), userId: SYSTEM_USER_ID })));
  nk.sqlExec('DELETE FROM storage WHERE collection = $1 AND user_id = $2 AND key LIKE $3', [
    PAIR_COLLECTION, SYSTEM_USER_ID, `%${groupId}%`,
  ]);
}

/**
 * Zapisuje punkty meczu w grupie i zwraca pole `points` do RESULT. Punkty dostaje tylko obecny członek.
 * Nigdy nie rzuca wyjątku: przy błędzie loguje (bez danych gracza) i zwraca null.
 */
export function awardGroupPoints(
  nk: nkruntime.Nakama,
  logger: nkruntime.Logger,
  matchId: string,
  groupId: string,
  mode: Mode,
  players: RankedPlayer[],
  winnerId: string | null,
  now: number,
): PointsResult | null {
  try {
    const members = currentMembers(nk, groupId);
    const playing = players.map((p) => p.userId).filter((id) => members.indexOf(id) >= 0);
    if (playing.length === 0) return null;
    let blocked: PointsBlock | undefined;
    if (players.some((p) => p.flagged)) {
      blocked = 'flagged';
      logger.warn(`Ranking grupy: mecz ${matchId} bez punktów, flaga autoklikera do przeglądu`);
    } else if (!claimPairSlot(nk, `${mode}_${groupId}_${pairKey(players[0].userId, players[1].userId)}`, now, GROUP_PAIR_LIMIT)) {
      blocked = 'pair_limit';
    }
    const gained = (id: string) => (blocked ? 0 : pointsFor(id, winnerId));
    const scores = update(nk, groupId, mode, now, (old) => {
      const scoring = playing.filter((id) => gained(id) > 0);
      if (scoring.length === 0) return null;
      const next = { ...old };
      for (const id of scoring) {
        next[id] = {
          points: (old[id]?.points ?? 0) + gained(id),
          wins: (old[id]?.wins ?? 0) + (id === winnerId ? 1 : 0),
          at: now,
        };
      }
      return next;
    });
    const out: PointsResult = {};
    for (const id of playing) {
      const total = scores[id]?.points ?? 0;
      out[id] = blocked ? { gained: 0, total, blocked } : { gained: gained(id), total };
    }
    return out;
  } catch (e) {
    logger.error(`Ranking grupy: zapis punktów meczu ${matchId} nieudany`);
    return null;
  } finally {
    forgetGone(nk, logger, matchId, groupId, players);
    forgetDeletedPlayers(nk, logger, matchId, players); // historia par z userId usuniętego konta
  }
}

/** Premia za wygrany turniej; nie liczy się jako wygrany mecz. Dostaje ją tylko obecny członek. */
export function addTournamentBonus(
  nk: nkruntime.Nakama, logger: nkruntime.Logger, groupId: string, mode: Mode, userId: string, now: number,
): void {
  if (currentMembers(nk, groupId).indexOf(userId) < 0) return;
  update(nk, groupId, mode, now, (old) => ({
    ...old,
    [userId]: { points: (old[userId]?.points ?? 0) + TOURNAMENT_BONUS, wins: old[userId]?.wins ?? 0, at: now },
  }));
  forgetGone(nk, logger, 'turnieju', groupId, [{ userId }]);
}

/** Gracz mógł wyjść, a grupa zniknąć już po sprawdzeniu członków, a przed zapisem punktów. */
function forgetGone(nk: nkruntime.Nakama, logger: nkruntime.Logger, matchId: string, groupId: string, players: { userId: string }[]): void {
  try {
    const members = currentMembers(nk, groupId);
    if (members.length === 0) return deleteGroupRanking(nk, groupId);
    for (const { userId } of players) if (members.indexOf(userId) < 0) forgetGroupPoints(nk, groupId, userId);
  } catch (e) {
    logger.error(`Ranking grupy: sprzątanie po meczu ${matchId} nieudane`);
  }
}
