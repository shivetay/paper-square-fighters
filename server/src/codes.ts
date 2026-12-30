// Kody, które gracz przesyła albo przepisuje: wejście do grupy (ADR 0014) i pokój wyzwania (ADR 0029).

/** 32 znaki bez mylących się 0/O i 1/I. Osiem znaków to 40 bitów: kodu nie da się zgadnąć próbami. */
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE_PATTERN = /^[A-HJ-NP-Z2-9]{8}$/;
/** Bajty UUID v4 bez tych, które mają stałe bity wersji i wariantu. */
const CODE_BYTES = [0, 1, 2, 3, 4, 5, 9, 10];

/** Kod z losowego UUID (generator kryptograficzny Nakamy). */
export function codeFromUuid(uuid: string): string {
  const hex = uuid.replace(/-/g, '');
  return CODE_BYTES.map((i) => CODE_ALPHABET[parseInt(hex.substr(i * 2, 2), 16) % 32]).join('');
}

/** Kod wpisany przez gracza: wielkość liter, spacje i myślniki bez znaczenia. null = to nie jest kod. */
export function parseCode(code: unknown): string | null {
  if (typeof code !== 'string' || code.length > 32) return null;
  const clean = code.toUpperCase().replace(/[\s-]/g, '');
  return CODE_PATTERN.test(clean) ? clean : null;
}

/** Wykonuje [change] z nowym kodem; przy zajętym kodzie losuje kolejny. */
export function withNewCode<T>(nk: nkruntime.Nakama, change: (code: string) => T): T {
  for (let i = 0; ; i++) {
    try {
      return change(codeFromUuid(nk.uuidv4()));
    } catch (e) {
      if (i >= 2) throw e;
    }
  }
}
