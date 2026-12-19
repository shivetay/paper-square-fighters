// Punkt wejścia modułu Nakamy.
import {
  matchInit,
  matchJoin,
  matchJoinAttempt,
  matchLeave,
  matchLoop,
  matchSignal,
  matchTerminate,
} from './match';

const MATCH_NAME = 'duel';

function InitModule(
  _ctx: nkruntime.Context,
  logger: nkruntime.Logger,
  nk: nkruntime.Nakama,
  initializer: nkruntime.Initializer,
) {
  initializer.registerMatch(MATCH_NAME, {
    matchInit,
    matchJoinAttempt,
    matchJoin,
    matchLeave,
    matchLoop,
    matchSignal,
    matchTerminate,
  });

  // Matchmaker sparował dwóch graczy: tworzymy autorytatywny mecz.
  initializer.registerMatchmakerMatched((_c, _l, n, _entries) => n.matchCreate(MATCH_NAME, { private: 'false' }));

  // Wyzwanie znajomego: prywatny mecz, klient dostaje matchId do linku.
  initializer.registerRpc('create_challenge', (_c, _l, n) =>
    JSON.stringify({ matchId: n.matchCreate(MATCH_NAME, { private: 'true' }) }),
  );

  // Ranking globalny (rating Glicko-2, nadpisywany).
  try {
    nk.leaderboardCreate('global_rating', true, nkruntime.SortOrder.DESCENDING, nkruntime.Operator.SET);
  } catch (e) {
    logger.debug('leaderboard global_rating już istnieje');
  }

  logger.info('Paper Square Fighters: moduł załadowany');
}

// Nakama wymaga globalnej referencji do InitModule.
// eslint-disable-next-line @typescript-eslint/no-unused-expressions
!InitModule && InitModule.bind(null);
