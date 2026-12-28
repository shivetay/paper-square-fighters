// Powiązanie konta z Google (ADR 0003, ADR 0013). Wbudowane AuthenticateGoogle i LinkGoogle zostają
// odrzucone (main.ts): importują e-mail oraz zdjęcie z konta Google. Zapisujemy tylko identyfikator.
import { deletePlayer, NO_AVATAR, readProfile, requireUser } from './profile';

/** Token ID od Google (JWT). Wzorzec odcina też kody autoryzacji, które Nakama próbowałaby wymienić. */
const TOKEN_PATTERN = /^[\w-]+\.[\w-]+\.[\w-]+$/;
const TOKEN_MAX = 4096;

/**
 * unavailable: serwer bez logowania Google; token: zły albo nie z naszej aplikacji; in_use: to konto Google
 * ma już inny profil; already_linked: gracz ma już inne konto Google; not_found: nie ma na co przełączyć.
 */
type GoogleError = 'unavailable' | 'token' | 'in_use' | 'already_linked' | 'not_found';

const refuse = (error: GoogleError, nick?: string) => JSON.stringify({ error, nick });

/** Kod gRPC z wyjątku Nakamy, np. „Unauthenticated”. */
function errorCode(e: unknown): string {
  const m = /code = (\w+)/.exec(String(e));
  return m ? m[1] : '';
}

/** Token z żądania {"token": string} albo powód odmowy. */
function readToken(ctx: nkruntime.Context, payload: string): { token: string } | { error: GoogleError } {
  // Bez google_auth.client_ids Nakama przyjęłaby token dowolnej aplikacji. Flagę ustawia razem z nimi
  // deploy/compose.yml i server/run-local.ps1.
  if (ctx.env?.GOOGLE_LOGIN !== 'on') return { error: 'unavailable' };
  let token: unknown;
  try {
    token = JSON.parse(payload)?.token;
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  if (typeof token !== 'string' || token.length > TOKEN_MAX || !TOKEN_PATTERN.test(token)) return { error: 'token' };
  return { token };
}

/** Kto ma to konto Google. null = nikt. Podpis, ważność i aplikację tokenu sprawdza Nakama. */
function findOwner(nk: nkruntime.Nakama, token: string): { userId: string | null } | { error: GoogleError } {
  try {
    return { userId: nk.authenticateGoogle(token, undefined, false, false).userId };
  } catch (e) {
    const code = errorCode(e);
    if (code === 'NotFound') return { userId: null };
    if (code === 'Unauthenticated') return { error: 'token' };
    throw e;
  }
}

/** Dopina konto Google do własnego profilu. Zwraca profil albo {error, nick?}; nick = zajmujący profil przy in_use. */
export function rpcLinkGoogle(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const read = readToken(ctx, payload);
  if ('error' in read) return refuse(read.error);
  const owner = findOwner(nk, read.token);
  if ('error' in owner) return refuse(owner.error);
  if (owner.userId && owner.userId !== userId) return refuse('in_use', readProfile(nk, owner.userId).nick);
  if (!owner.userId) {
    const user = nk.accountGetId(userId).user;
    if (user.googleId) return refuse('already_linked');
    // Nakama wpisuje imię i zdjęcie z Google w puste pola, a te widzą inni gracze. Dlatego nie mogą być puste.
    nk.accountUpdateId(
      userId, null, user.displayName || user.username, null, null, null, user.avatarUrl ? null : NO_AVATAR, null,
    );
    nk.linkGoogle(userId, read.token, false);
  }
  return JSON.stringify(readProfile(nk, userId));
}

/**
 * Przenosi to urządzenie na profil zapisany na koncie Google i usuwa dotychczasowy profil urządzenia: bez
 * urządzenia nikt by się do niego nie dostał. Punktów nie łączymy. Klient woła to po zgodzie gracza.
 * Przerwanie po usunięciu nie szkodzi: gracz łączy Google jeszcze raz.
 */
export function rpcSwitchToGoogle(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const read = readToken(ctx, payload);
  if ('error' in read) return refuse(read.error);
  const owner = findOwner(nk, read.token);
  if ('error' in owner) return refuse(owner.error);
  const saved = owner.userId;
  if (!saved) return refuse('not_found');
  if (saved !== userId) {
    const current = nk.accountGetId(userId);
    if (current.user.googleId) return refuse('already_linked');
    deletePlayer(nk, userId);
    for (const device of current.devices) nk.linkDevice(saved, device.id);
    logger.info('Urządzenie przełączone na profil z konta Google');
  }
  return JSON.stringify(readProfile(nk, saved));
}
