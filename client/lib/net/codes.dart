// Kody, które gracz przesyła albo przepisuje: grupa (ADR 0014) i pokój wyzwania (ADR 0029).

final _code = RegExp(r'^[A-HJ-NP-Z2-9]{8}$');

/// Kod do pokazania graczowi: K7QX-2MPA.
String displayCode(String code) => code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

/// Kod wpisany przez gracza albo z linku, jak parseCode w server/src/codes.ts. null = to nie jest kod.
String? parseCode(String text) {
  final clean = text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return _code.hasMatch(clean) ? clean : null;
}
