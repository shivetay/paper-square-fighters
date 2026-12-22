// Czysta logika planszy. Bez zależności od Nakamy, żeby dało się ją testować.
// Zasady: docs/01-koncepcja.md

export const EMPTY = 0;
export const PLAYER_A = 1; // baza na dole
export const PLAYER_B = 2; // baza na górze

export type Owner = 0 | 1 | 2;
export type Cell = [number, number]; // [x, y]
export type Change = [number, number, Owner];

export interface Board {
  w: number;
  h: number;
  cells: Owner[]; // indeks y * w + x
  bases: { [p: number]: Cell };
}

const DIRS: Cell[] = [[0, -1], [0, 1], [-1, 0], [1, 0]];

// 13 × 18: blisko proporcji A4 (1 : 1,385 przy 1 : 1,414); nieparzysta szerokość, żeby bazy stały na środku.
export function createBoard(w = 13, h = 18): Board {
  const mid = Math.floor(w / 2);
  const b: Board = {
    w,
    h,
    cells: new Array(w * h).fill(EMPTY),
    bases: { [PLAYER_A]: [mid, h - 1], [PLAYER_B]: [mid, 0] },
  };
  set(b, b.bases[PLAYER_A], PLAYER_A);
  set(b, b.bases[PLAYER_B], PLAYER_B);
  return b;
}

export function get(b: Board, [x, y]: Cell): Owner {
  return b.cells[y * b.w + x];
}

function set(b: Board, [x, y]: Cell, o: Owner) {
  b.cells[y * b.w + x] = o;
}

function inside(b: Board, [x, y]: Cell) {
  return x >= 0 && y >= 0 && x < b.w && y < b.h;
}

function neighbours(b: Board, [x, y]: Cell): Cell[] {
  return DIRS.map(([dx, dy]) => [x + dx, y + dy] as Cell).filter((c) => inside(b, c));
}

/**
 * Czy kratka sąsiaduje z kratką gracza p. Bez tworzenia tablic, bo wybór kratki pyta o każde pole planszy,
 * a w Combo jeden Moment zamalowuje kilkaset kratek.
 */
function touches(b: Board, x: number, y: number, p: Owner): boolean {
  const i = y * b.w + x;
  return (y > 0 && b.cells[i - b.w] === p) || (y < b.h - 1 && b.cells[i + b.w] === p)
    || (x > 0 && b.cells[i - 1] === p) || (x < b.w - 1 && b.cells[i + 1] === p);
}

export const opponent = (p: Owner): Owner => (p === PLAYER_A ? PLAYER_B : PLAYER_A);

const isBase = (b: Board, [x, y]: Cell) =>
  [b.bases[PLAYER_A], b.bases[PLAYER_B]].some(([bx, by]) => bx === x && by === y);

/**
 * Wybiera kratkę, którą zajmie gracz p, albo null.
 * attack=true: kratki przeciwnika mają pierwszeństwo (wygrany Moment).
 * attack=false: tylko puste kratki, rzędami od bazy (wzrost automatyczny w Momencie, wypełnianie w Szale).
 */
export function pickTarget(b: Board, p: Owner, attack = true): Cell | null {
  const opp = opponent(p);
  const [ox, oy] = b.bases[opp];
  const mid = Math.floor(b.w / 2);
  // Strona "lewa" z perspektywy gracza: dla B (patrzy z góry) lustrzanie.
  const leftFirst = (x: number) => (p === PLAYER_A ? x : b.w - 1 - x);

  let best: Cell | null = null;
  let bestKey: number[] | null = null;
  for (let y = 0; y < b.h; y++) {
    for (let x = 0; x < b.w; x++) {
      const owner = b.cells[y * b.w + x];
      if (owner === p) continue;
      if (!attack && owner !== EMPTY) continue;
      if (!touches(b, x, y, p) || isBase(b, [x, y])) continue;
      const py = b.bases[p][1];
      const key = attack
        ? [
            owner === opp ? 0 : 1, // 1. kratka przeciwnika ma pierwszeństwo
            Math.abs(x - ox) + Math.abs(y - oy), // 2. najbliżej bazy przeciwnika
            Math.abs(x - mid), // 3. bliżej środka
            leftFirst(x), // 4. stała kolejność
          ]
        : [
            Math.abs(y - py), // wzrost rzędami: najpierw cały rząd bazy, potem kolejny (ADR 0008)
            Math.abs(x - mid), // w rzędzie od środka na boki
            leftFirst(x),
          ];
      if (!bestKey || lexLess(key, bestKey)) {
        best = [x, y];
        bestKey = key;
      }
    }
  }
  return best;
}

function lexLess(a: number[], b: number[]) {
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return a[i] < b[i];
  return false;
}

/**
 * Następna kratka piramidy pod czubkiem [tip], od podstawy. Najmniejsza suma rzędu od własnej bazy
 * i odległości od kolumny czubka, potem kratka przeciwnika przed pustą, bliżej środka, lewa przed prawą.
 * Zbocza rosną od krawędzi kartki w stronę czubka (ADR 0008).
 */
export function pickSlope(b: Board, p: Owner, tip: Cell): Cell | null {
  const opp = opponent(p);
  const py = b.bases[p][1];
  const mid = Math.floor(b.w / 2);
  const leftFirst = (x: number) => (p === PLAYER_A ? x : b.w - 1 - x);
  let best: Cell | null = null;
  let bestKey: number[] | null = null;
  for (let y = 0; y < b.h; y++) {
    for (let x = 0; x < b.w; x++) {
      const owner = b.cells[y * b.w + x];
      if (owner === p) continue;
      if (!touches(b, x, y, p) || isBase(b, [x, y])) continue;
      const key = [
        Math.abs(y - py) + Math.abs(x - tip[0]),
        owner === opp ? 0 : 1,
        Math.abs(x - mid),
        leftFirst(x),
      ];
      if (!bestKey || lexLess(key, bestKey)) {
        best = [x, y];
        bestKey = key;
      }
    }
  }
  return best;
}

/** Gracz p zajmuje jedną kratkę według reguły wyboru. Zwraca listę zmienionych kratek. */
export function claim(b: Board, p: Owner, attack = true): Change[] {
  const target = pickTarget(b, p, attack);
  return target ? claimAt(b, p, target) : [];
}

function claimAt(b: Board, p: Owner, target: Cell): Change[] {
  const opp = opponent(p);
  const wasOpp = get(b, target) === opp;
  set(b, target, p);
  const changes: Change[] = [[target[0], target[1], p]];
  if (wasOpp) {
    for (const c of cutOff(b, opp)) {
      set(b, c, EMPTY);
      changes.push([c[0], c[1], EMPTY]);
    }
  }
  return changes;
}

/** Jedna pusta kratka: wzrost automatyczny (Moment) albo tap przy wypełnianiu kartki (Szał). */
export const grow = (b: Board, p: Owner): Change[] => claim(b, p, false);

/**
 * Wygrany Moment (i bonus): gracz p przesuwa czubek o ⌈2n/3⌉ kratek do przodu według reguły ataku
 * (PERFEKT 4, DOBRZE 2, OK 2), a potem zamalowuje całą piramidę pod czubkiem: każdą kratkę, dla której
 * rząd od własnej bazy + odległość od kolumny czubka jest mniejsza niż rząd czubka (zbocza 45°, do krawędzi
 * kartki). Kolejność według pickSlope, kratki przeciwnika z odcinaniem jak zwykle. ADR 0008.
 */
export function claimMany(b: Board, p: Owner, n: number): Change[] {
  const out: Change[] = [];
  let tip: Cell | null = null;
  const forward = Math.ceil((2 * n) / 3);
  for (let i = 0; i < forward; i++) {
    const t = pickTarget(b, p);
    if (!t) break;
    tip = t;
    out.push(...claimAt(b, p, t));
  }
  if (!tip) return out;
  const py = b.bases[p][1];
  const top = Math.abs(tip[1] - py);
  for (;;) {
    const c = pickSlope(b, p, tip);
    if (!c || Math.abs(c[1] - py) + Math.abs(c[0] - tip[0]) >= top) break;
    out.push(...claimAt(b, p, c));
  }
  return out;
}

/**
 * Kratki, którymi szpica gracza p otacza bazę przeciwnika, po kolei: obok czubka i obok bazy,
 * najpierw z lewej (z perspektywy gracza), potem z prawej.
 */
function siege(b: Board, p: Owner): Cell[] {
  const [x, oy] = b.bases[opponent(p)];
  const dir = oy < b.bases[p][1] ? -1 : 1;
  return [[x + dir, oy - dir], [x + dir, oy], [x - dir, oy - dir], [x - dir, oy]];
}

/**
 * Szpica w Szale (ADR 0020), przeciąganie liny: tap gracza p przesuwa front w środkowej kolumnie
 * o jedną kratkę w stronę bazy przeciwnika, a pod bazą zajmuje kolejną kratkę wokół niej. Obie szpice
 * idą tą samą drogą, więc gdy rywal otacza bazę gracza p, tap najpierw odbiera ostatnią z tych kratek.
 */
export function claimSpike(b: Board, p: Owner): Change[] {
  const opp = opponent(p);
  const lost = siege(b, opp).filter((c) => get(b, c) === opp).pop();
  if (lost) return claimAt(b, p, lost);
  const [x, y] = b.bases[p];
  const oy = b.bases[opp][1];
  const dir = oy < y ? -1 : 1;
  for (let cy = y + dir; cy !== oy; cy += dir) {
    if (get(b, [x, cy]) !== p) return claimAt(b, p, [x, cy]);
  }
  const next = siege(b, p).filter((c) => get(b, c) !== p)[0];
  return next ? claimAt(b, p, next) : [];
}

/** Kratki gracza p, które straciły połączenie z jego bazą. */
function cutOff(b: Board, p: Owner): Cell[] {
  const seen = new Set<number>();
  const stack: Cell[] = [b.bases[p]];
  seen.add(b.bases[p][1] * b.w + b.bases[p][0]);
  while (stack.length) {
    const c = stack.pop()!;
    for (const n of neighbours(b, c)) {
      const i = n[1] * b.w + n[0];
      if (!seen.has(i) && get(b, n) === p) {
        seen.add(i);
        stack.push(n);
      }
    }
  }
  const lost: Cell[] = [];
  b.cells.forEach((o, i) => {
    if (o === p && !seen.has(i)) lost.push([i % b.w, Math.floor(i / b.w)]);
  });
  return lost;
}

/** Nokaut: wszyscy sąsiedzi bazy p należą do przeciwnika. */
export function isKnockedOut(b: Board, p: Owner): boolean {
  const opp = opponent(p);
  return neighbours(b, b.bases[p]).every((n) => get(b, n) === opp);
}

export function score(b: Board, p: Owner): number {
  return b.cells.filter((o) => o === p).length;
}
