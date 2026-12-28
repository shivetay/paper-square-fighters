// Co minutę sprawdza z zewnątrz, czy gracze połączą się z serwerem, i zgłasza to do healthchecks.io.
// Brak zgłoszeń przez 3 minuty to alarm, więc awaria samego Workera też go włącza. Opis: deploy/README.md, ADR 0032.
const GAME_URL = 'https://api.paperfighters.com/healthcheck';

export default {
  async scheduled(_controller, env) {
    const game = await get(GAME_URL);
    if (game.status !== 200) throw new Error(`serwer gry: HTTP ${game.status}`);
    const ping = await get(env.PING_URL);
    if (!ping.ok) throw new Error(`healthchecks.io: HTTP ${ping.status}`);
  },
};

const get = (url) => fetch(url, { cache: 'no-store', redirect: 'manual', signal: AbortSignal.timeout(10_000) });
