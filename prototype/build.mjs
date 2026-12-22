// Skleja zasady z serwera, przebieg meczu (Moment, Combo i Szał) i ekran w jeden plik index.html.
// Użycie: node prototype/build.mjs (Node 22.13+, bez instalowania czegokolwiek)
import { readFileSync, writeFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const plain = (js) => js.replace(/^import .*$/gm, '').replace(/^export /gm, '');
const game = [
  stripTypeScriptTypes(read('../server/src/board.ts')),
  stripTypeScriptTypes(read('../server/src/moment.ts')),
  stripTypeScriptTypes(read('../server/src/combo.ts')),
  stripTypeScriptTypes(read('../server/src/frenzy.ts')),
  read('./match.js'),
  read('./frenzy.js'),
].map(plain).join('\n').replace(/[ \t]+$/gm, '');

writeFileSync(new URL('./index.html', import.meta.url), read('./template.html').replace('/*GAME*/', () => game));
