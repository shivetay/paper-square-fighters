// Punkt wejścia modułu Nakamy.
// Nakama (JS) wymaga, by każdy rejestrowany handler był nazwaną funkcją najwyższego poziomu.
import { rpcGetCosmetics, rpcUpdateCosmetics } from './cosmetics';
import { beforeMatchmakerAdd, rpcGetEnergy } from './energy';
import { FRENZY_BOT_TAPS_PER_S } from './frenzy';
import { rpcListFriends, rpcUpdateFriends } from './friends';
import { rpcLinkGoogle, rpcSwitchToGoogle } from './google';
import {
  rpcAddGroupFriend,
  rpcCreateGroup,
  rpcDeleteGroup,
  rpcGetGroup,
  rpcGroupTournament,
  rpcJoinGroup,
  rpcLeaveGroup,
  rpcListGroups,
  rpcUpdateGroup,
} from './groups';
import { archiveMissedYear, onLeaderboardReset, rpcGetHallOfFame } from './hall_of_fame';
import {
  afterAuthenticateDevice,
  beforeAuthenticateDevice,
  rejectDeleteAccount,
  rejectRequest,
  rpcDeleteAccount,
  rpcGetNicks,
  rpcGetProfile,
  rpcUpdateProfile,
} from './profile';
import { onGooglePurchaseNotification, rpcClaimPurchase, rpcGetPurchases } from './purchases';
import { createLeaderboards, Mode, parseMode } from './ranking';
import { DUEL_MATCH } from './tournament';
import {
  matchInit,
  matchJoin,
  matchJoinAttempt,
  matchLeave,
  matchLoop,
  matchSignal,
  matchTerminate,
} from './match';

// Te hooki są w Nakamie 3.43, a brakuje ich w typach.
declare global {
  namespace nkruntime {
    interface Initializer {
      registerBeforeValidatePurchaseFacebookInstant(fn: () => never): void;
      registerBeforeListSubscriptions(fn: () => never): void;
      registerBeforeGetSubscription(fn: () => never): void;
    }
  }
}

/** Precyzja bota (odchylenie tapu w ms) dla poziomów z klienta. */
const BOT_SIGMA_MS: { [level: string]: number } = { easy: 140, normal: 70, hard: 35 };

function readMode(payload: string): Mode {
  try {
    return parseMode(JSON.parse(payload || '{}').mode);
  } catch (e) {
    return 'moment';
  }
}

// Matchmaker sparował dwóch graczy: tworzymy autorytatywny mecz.
// Tryb z właściwości zgłoszenia (string property "mode"): "moment" (domyślnie), "frenzy" albo "combo".
function onMatchmakerMatched(
  _c: nkruntime.Context, _l: nkruntime.Logger, n: nkruntime.Nakama, entries: nkruntime.MatchmakerResult[],
): string {
  const mode = parseMode(entries[0]?.properties?.mode);
  // Do meczu wejdą tylko sparowani gracze.
  const players = JSON.stringify(entries.map((e) => e.presence.userId));
  return n.matchCreate(DUEL_MATCH, { private: 'false', mode, players });
}

// Wyzwanie znajomego: prywatny mecz, klient dostaje matchId do linku.
function rpcCreateChallenge(_c: nkruntime.Context, _l: nkruntime.Logger, n: nkruntime.Nakama, payload: string): string {
  return JSON.stringify({ matchId: n.matchCreate(DUEL_MATCH, { private: 'true', mode: readMode(payload) }) });
}

// Mecz z botem na serwerze (trening albo brak przeciwnika w kolejce). Nie wpływa na ranking.
// payload: {"level": "easy" | "normal" | "hard", "mode": "moment" | "frenzy" | "combo"}
// Moment i Combo: poziom to precyzja tapu bota; Szał: tempo bota w tapach na sekundę.
function rpcCreateBotMatch(c: nkruntime.Context, _l: nkruntime.Logger, n: nkruntime.Nakama, payload: string): string {
  if (!c.userId) throw Error('wymagane zalogowanie');
  let level = 'normal';
  try {
    const l = JSON.parse(payload || '{}').level;
    if (BOT_SIGMA_MS[l]) level = l;
  } catch (e) {
    // domyślny poziom
  }
  const mode = readMode(payload);
  const bot = mode === 'frenzy'
    ? { botTapsPerS: String(FRENZY_BOT_TAPS_PER_S[level]) }
    : { botSigmaMs: String(BOT_SIGMA_MS[level]) };
  const matchId = n.matchCreate(DUEL_MATCH, {
    private: 'true',
    mode,
    ...bot,
    players: JSON.stringify([c.userId]), // do meczu z botem wejdzie tylko twórca
  });
  return JSON.stringify({ matchId });
}

function InitModule(
  _ctx: nkruntime.Context,
  logger: nkruntime.Logger,
  nk: nkruntime.Nakama,
  initializer: nkruntime.Initializer,
) {
  initializer.registerMatch(DUEL_MATCH, {
    matchInit,
    matchJoinAttempt,
    matchJoin,
    matchLeave,
    matchLoop,
    matchSignal,
    matchTerminate,
  });
  initializer.registerMatchmakerMatched(onMatchmakerMatched);
  initializer.registerRtBefore('MatchmakerAdd', beforeMatchmakerAdd);
  // Kolejka drużynowa prowadzi do tych samych meczów, a omijałaby sprawdzenie energii (ADR 0017).
  initializer.registerRtBefore('PartyMatchmakerAdd', rejectRequest);
  initializer.registerRpc('get_energy', rpcGetEnergy);
  initializer.registerRpc('create_challenge', rpcCreateChallenge);
  initializer.registerRpc('create_bot_match', rpcCreateBotMatch);
  initializer.registerRpc('get_profile', rpcGetProfile);
  initializer.registerRpc('update_profile', rpcUpdateProfile);
  initializer.registerRpc('delete_account', rpcDeleteAccount);
  initializer.registerRpc('get_nicks', rpcGetNicks);
  initializer.registerRpc('get_hall_of_fame', rpcGetHallOfFame);
  initializer.registerRpc('get_cosmetics', rpcGetCosmetics);
  initializer.registerRpc('update_cosmetics', rpcUpdateCosmetics);
  initializer.registerRpc('link_google', rpcLinkGoogle);
  initializer.registerRpc('switch_to_google', rpcSwitchToGoogle);
  initializer.registerRpc('list_friends', rpcListFriends);
  initializer.registerRpc('update_friends', rpcUpdateFriends);
  initializer.registerRpc('list_groups', rpcListGroups);
  initializer.registerRpc('get_group', rpcGetGroup);
  initializer.registerRpc('create_group', rpcCreateGroup);
  initializer.registerRpc('join_group', rpcJoinGroup);
  initializer.registerRpc('add_group_friend', rpcAddGroupFriend);
  initializer.registerRpc('update_group', rpcUpdateGroup);
  initializer.registerRpc('leave_group', rpcLeaveGroup);
  initializer.registerRpc('delete_group', rpcDeleteGroup);
  initializer.registerRpc('group_tournament', rpcGroupTournament);
  initializer.registerRpc('get_purchases', rpcGetPurchases);
  initializer.registerRpc('claim_purchase', rpcClaimPurchase);

  initializer.registerBeforeAuthenticateDevice(beforeAuthenticateDevice);
  initializer.registerAfterAuthenticateDevice(afterAuthenticateDevice);
  // Profil i usuwanie konta tylko przez RPC powyżej: wbudowane API ominęłoby filtr nicków i czyszczenie danych.
  initializer.registerBeforeUpdateAccount(rejectRequest);
  initializer.registerBeforeDeleteAccount(rejectDeleteAccount);
  // Storage zapisuje tylko serwer. Bez tego gracz sam utworzyłby swój rekord, np. z energią 999.
  initializer.registerBeforeWriteStorageObjects(rejectRequest);
  initializer.registerBeforeDeleteStorageObjects(rejectRequest);
  // Te listy oddają każdemu identyfikator konta Google gracza. Nicki daje RPC get_nicks.
  initializer.registerBeforeGetUsers(rejectRequest);
  initializer.registerBeforeListFriends(rejectRequest);
  initializer.registerBeforeListFriendsOfFriends(rejectRequest);
  initializer.registerBeforeListGroupUsers(rejectRequest);
  // Znajomi tylko przez RPC powyżej (ADR 0026): wbudowane API ominęłoby limity i pozwalało zapraszać po samym userId.
  initializer.registerBeforeAddFriends(rejectRequest);
  initializer.registerBeforeDeleteFriends(rejectRequest);
  initializer.registerBeforeBlockFriends(rejectRequest);
  initializer.registerBeforeImportFacebookFriends(rejectRequest);
  initializer.registerBeforeImportSteamFriends(rejectRequest);
  // Grupy tylko przez RPC powyżej (ADR 0014): wbudowane API ominęłoby filtr nazw, kod i limity, a lista grup zdradza kody.
  initializer.registerBeforeListGroups(rejectRequest);
  initializer.registerBeforeListUserGroups(rejectRequest);
  initializer.registerBeforeCreateGroup(rejectRequest);
  initializer.registerBeforeUpdateGroup(rejectRequest);
  initializer.registerBeforeDeleteGroup(rejectRequest);
  initializer.registerBeforeJoinGroup(rejectRequest);
  initializer.registerBeforeLeaveGroup(rejectRequest);
  initializer.registerBeforeAddGroupUsers(rejectRequest);
  initializer.registerBeforeKickGroupUsers(rejectRequest);
  initializer.registerBeforeBanGroupUsers(rejectRequest);
  initializer.registerBeforePromoteGroupUsers(rejectRequest);
  initializer.registerBeforeDemoteGroupUsers(rejectRequest);
  // Gra nie ma czatu: bez wejścia na kanał nie da się nic wysłać ani przeczytać.
  initializer.registerRtBefore('ChannelJoin', rejectRequest);
  initializer.registerRtBefore('ChannelMessageSend', rejectRequest);
  initializer.registerBeforeListChannelMessages(rejectRequest);
  // Loguje tylko konto urządzenia; pozostałe sposoby też pozwalają podać własną nazwę konta. Google dopina
  // i przełącza RPC (google.ts).
  initializer.registerBeforeAuthenticateApple(rejectRequest);
  initializer.registerBeforeAuthenticateCustom(rejectRequest);
  initializer.registerBeforeAuthenticateEmail(rejectRequest);
  initializer.registerBeforeAuthenticateFacebook(rejectRequest);
  initializer.registerBeforeAuthenticateFacebookInstantGame(rejectRequest);
  initializer.registerBeforeAuthenticateGameCenter(rejectRequest);
  initializer.registerBeforeAuthenticateGoogle(rejectRequest);
  initializer.registerBeforeAuthenticateSteam(rejectRequest);
  // Dopięcie e-maila zapisałoby dane osobowe, a odpięcie urządzenia osierociłoby konto.
  initializer.registerBeforeLinkApple(rejectRequest);
  initializer.registerBeforeLinkCustom(rejectRequest);
  initializer.registerBeforeLinkDevice(rejectRequest);
  initializer.registerBeforeLinkEmail(rejectRequest);
  initializer.registerBeforeLinkFacebook(rejectRequest);
  initializer.registerBeforeLinkFacebookInstantGame(rejectRequest);
  initializer.registerBeforeLinkGameCenter(rejectRequest);
  initializer.registerBeforeLinkGoogle(rejectRequest);
  initializer.registerBeforeLinkSteam(rejectRequest);
  initializer.registerBeforeUnlinkApple(rejectRequest);
  initializer.registerBeforeUnlinkCustom(rejectRequest);
  initializer.registerBeforeUnlinkDevice(rejectRequest);
  initializer.registerBeforeUnlinkEmail(rejectRequest);
  initializer.registerBeforeUnlinkFacebook(rejectRequest);
  initializer.registerBeforeUnlinkFacebookInstantGame(rejectRequest);
  initializer.registerBeforeUnlinkGameCenter(rejectRequest);
  initializer.registerBeforeUnlinkGoogle(rejectRequest);
  initializer.registerBeforeUnlinkSteam(rejectRequest);

  // Zakupy tylko przez RPC powyżej (ADR 0033): wbudowane API zapisałoby zakup z pominięciem naszych zasad.
  initializer.registerBeforeValidatePurchaseApple(rejectRequest);
  initializer.registerBeforeValidatePurchaseGoogle(rejectRequest);
  initializer.registerBeforeValidatePurchaseHuawei(rejectRequest);
  initializer.registerBeforeValidatePurchaseFacebookInstant(rejectRequest);
  initializer.registerBeforeValidatePurchaseSamsung(rejectRequest);
  initializer.registerBeforeValidateSubscriptionApple(rejectRequest);
  initializer.registerBeforeValidateSubscriptionGoogle(rejectRequest);
  initializer.registerBeforeListSubscriptions(rejectRequest);
  initializer.registerBeforeGetSubscription(rejectRequest);
  initializer.registerPurchaseNotificationGoogle(onGooglePurchaseNotification);

  initializer.registerLeaderboardReset(onLeaderboardReset);
  createLeaderboards(nk, logger);
  archiveMissedYear(nk, logger, Date.now());

  logger.info('Paper Square Fighters: moduł załadowany');
}

// Nakama wymaga globalnej referencji do InitModule.
// eslint-disable-next-line @typescript-eslint/no-unused-expressions
!InitModule && InitModule.bind(null);
