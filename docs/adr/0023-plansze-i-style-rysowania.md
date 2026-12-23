# ADR 0023: Nowe plansze i płatne style rysowania kratek

- **Status:** przyjęty
- **Data:** 2026-12-23
- **Issue:** #33, #38

## Kontekst

Sklep ([ADR 0022](0022-sklep-z-kosmetykami.md)) ma awatary, emotki i 4 kartki. Właściciel chce więcej plansz
(jednokolorowe, brystol) i możliwości zakupu innego sposobu rysowania kratek, np. plamy farby albo innego kształtu
wypełnienia. Dotąd każda kratka była kreskowana długopisem.

## Decyzja

- **Plansze:** 6 nowych, płatnych: kremowa, miętowa, błękitna, lawendowa, biały brystol i różowy brystol. Wszystkie są
  jasne. Kratki na nich są blade i tylko w polu gry. Planszę nadal widzi tylko jej właściciel.
- **Style rysowania:** nowa grupa, w grze „Pens”. Kreskowanie długopisem jest darmowe. Płatnych jest 6: plama farby,
  zakreślacz, kredka, kropki, krzyżyki, spirala. Gracz wybiera jeden styl z jednej listy.
- **Kolor zostaje:** własne kratki są niebieskie, rywala czerwone, a baza wygląda zawsze tak samo.
- **Styl widzą obaj gracze.** Serwer sprawdza posiadanie i wysyła styl w `PHASE` razem z awatarem. Bot kreskuje długopisem.
- **Wybór** w zakładce „Pens” w sklepie i w sekcji „Your pen” w profilu. Działa w każdym trybie i w treningu.
- **Zakupy** bez zmian: do czasu płatności (#34) płatne rzeczy mają podpis „Coming soon”.

## Rozważane opcje

- **Styl widoczny tylko dla właściciela** (odrzucona): bez zmiany protokołu, ale gracz nie ma się czym pochwalić.
- **Osobno narzędzie i osobno kształt** (odrzucona): więcej kombinacji do sprawdzenia pod kątem czytelności i trudniejszy wybór.
- **Ciemne plansze** (odrzucona): niebieski i czerwony tusz są na nich nieczytelne, potrzebne byłyby osobne kolory graczy. (zmienione przez [ADR 0025](0025-motywy-gry.md) dla motywów innych niż Notebook)

## Konsekwencje

- Serwer: nowe pole `pen` w `get_cosmetics` i `update_cosmetics`, mapa `pens` w `PHASE`. Przy wejściu do meczu serwer
  czyta jeden wpis więcej.
- Zmodyfikowany klient może pokazać sobie płatny styl na własnym ekranie, ale serwer go nie zapisze ani nie przekaże rywalowi.
- Starsza aplikacja pomija nowe pola i pokazuje kreskowanie. Nowa aplikacja ze starszym serwerem też.
- Nowe dane gracza: styl rysowania. Rywal widzi go w meczu. Znika razem z kontem.
- Nowy styl trzeba sprawdzić na każdej kartce: test pilnuje, że kratka jest wyraźna i nie wychodzi poza swoje pole.
- Zasady gry i prototyp bez zmian.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: animacja zdobytych kratek.
- `docs/02-architektura.md`: `pens` w `PHASE`, pole `pen` w RPC kosmetyków.
- `docs/03-monetyzacja.md`: tabela kosmetyków.
- `docs/04-roadmapa.md`: etap 6.
- `AGENTS.md`, `README.md`: mapa plików, status.
