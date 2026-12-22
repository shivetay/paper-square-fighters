// Energia (ADR 0017): szybki mecz z człowiekiem kosztuje 1, energia odnawia się z czasem.
// Stan zna i zapisuje tylko serwer; klient go wyłącznie pokazuje.
import { requireUser } from './profile';

export const ENERGY_MAX = 25;
export const ENERGY_REGEN_MS = 20 * 60 * 1000;
/** Storage gracza (znika razem z kontem), bez odczytu i zapisu dla klienta. */
export const ENERGY_COLLECTION = 'energy';
const ENERGY_KEY = 'state';
const WRITE_RETRIES = 3;

/** [value] energii w chwili [at], od której liczy się następna jednostka. */
interface Stored {
  value: number;
  at: number;
}

export interface Energy {
  energy: number;
  max: number;
  nextInMs: number; // za ile wróci następna; 0 = nic się nie odnawia
}

/** Limit działa tylko na serwerze z `--runtime.env ENERGY=on`. */
export function energyEnabled(ctx: nkruntime.Context): boolean {
  return ctx.env?.ENERGY === 'on';
}

/** Dolicza odnowioną energię. Przy pełnej odliczanie rusza dopiero od wydania. */
function regen(s: Stored, now: number): Stored {
  const gained = Math.max(0, Math.floor((now - s.at) / ENERGY_REGEN_MS));
  if (s.value + gained >= ENERGY_MAX) return { value: Math.max(s.value, ENERGY_MAX), at: now };
  return { value: s.value + gained, at: s.at + gained * ENERGY_REGEN_MS };
}

function read(nk: nkruntime.Nakama, userIds: string[], now: number): { [userId: string]: Stored & { version: string } } {
  const rows = nk.storageRead(userIds.map((userId) => ({ collection: ENERGY_COLLECTION, key: ENERGY_KEY, userId })));
  const out: { [userId: string]: Stored & { version: string } } = {};
  for (const id of userIds) {
    const row = rows.find((r) => r.userId === id);
    const stored = row ? (row.value as Stored) : { value: ENERGY_MAX, at: now };
    out[id] = { ...regen(stored, now), version: row ? row.version : '*' };
  }
  return out;
}

export function readEnergy(nk: nkruntime.Nakama, userId: string, now: number): Energy {
  const { value, at } = read(nk, [userId], now)[userId];
  // Górna granica: po cofnięciu zegara serwera [at] jest w przyszłości.
  const nextInMs = value >= ENERGY_MAX ? 0 : Math.min(ENERGY_REGEN_MS, at + ENERGY_REGEN_MS - now);
  return { energy: value, max: ENERGY_MAX, nextInMs };
}

/**
 * Pobiera 1 energię od każdego gracza, w jednej transakcji. Zwraca graczy bez energii; wtedy nie płaci nikt.
 * Awaria bazy nie psuje meczu, na który obaj czekają: gra się wtedy bez opłaty.
 */
export function chargeMatch(nk: nkruntime.Nakama, logger: nkruntime.Logger, userIds: string[], now: number): string[] {
  for (let i = 0; i <= WRITE_RETRIES; i++) {
    try {
      const all = read(nk, userIds, now);
      const broke = userIds.filter((id) => all[id].value < 1);
      if (broke.length) return broke;
      // Wersja chroni przed zgubieniem opłaty, gdy ten sam gracz zaczyna dwa mecze naraz.
      nk.storageWrite(userIds.map((userId) => ({
        collection: ENERGY_COLLECTION,
        key: ENERGY_KEY,
        userId,
        value: { value: all[userId].value - 1, at: all[userId].at },
        version: all[userId].version,
        permissionRead: 0 as const,
        permissionWrite: 0 as const,
      })));
      return [];
    } catch (e) {
      // konflikt wersji: odczyt i zapis od nowa
    }
  }
  logger.error('Energia: opłata za mecz nieudana, mecz bez opłaty');
  return [];
}

/** Hook „before” kolejki: bez energii nie ma szukania rywala. Klient rozpoznaje odmowę przez get_energy. */
export function beforeMatchmakerAdd(
  ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, envelope: nkruntime.EnvelopeMatchmakerAdd,
): nkruntime.EnvelopeMatchmakerAdd {
  if (energyEnabled(ctx) && readEnergy(nk, requireUser(ctx), Date.now()).energy < 1) throw Error('no_energy');
  return envelope;
}

/** Własna energia: {enabled: true, energy, max, nextInMs} albo {enabled: false}, gdy serwer nie ma limitu. */
export function rpcGetEnergy(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const userId = requireUser(ctx);
  if (!energyEnabled(ctx)) return JSON.stringify({ enabled: false });
  return JSON.stringify({ enabled: true, ...readEnergy(nk, userId, Date.now()) });
}
