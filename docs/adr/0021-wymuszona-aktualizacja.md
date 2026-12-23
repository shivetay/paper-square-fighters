# ADR 0021: Wymuszona aktualizacja z Google Play

- **Status:** przyjęty
- **Data:** 2026-12-23
- **Issue:** brak

## Kontekst

Gracze z różnymi wersjami aplikacji grają na tym samym serwerze. Właściciel chce, żeby każdy grał na najnowszej.
Wydanie trafia najpierw na test wewnętrzny, a na produkcję przechodzi ręcznie
([ADR 0005](0005-wydania-android-test-wewnetrzny.md)), więc „najnowsza” znaczy co innego dla testera i dla gracza.

## Decyzja

1. Minimalną wersją jest zawsze najnowsza, którą Google Play udostępnia danemu graczowi na jego ścieżce.
   Pyta o nią aplikacja przez Google Play In-App Updates (tryb immediate, pakiet `in_app_update`).
2. Zablokowana jest cała gra: rusza pełnoekranowa aktualizacja Google, a po jej anulowaniu albo błędzie zostaje
   ekran „Update required” z jednym przyciskiem „Update”. Cofnięcie go nie zamyka. Okno sklepu wraca tylko
   z przycisku.
3. Gra sprawdza wersję w tle przy starcie i po każdym powrocie na pierwszy plan. Nie przerywa meczu ani treningu:
   blokada czeka, aż na wierzchu będzie menu, i nie nakłada się z formularzem zgody
   ([ADR 0018](0018-zgoda-na-reklamy.md)).
4. Gdy sprawdzenie się nie uda (brak sieci, błąd Play, APK spoza sklepu), gracz gra normalnie. Blokada, która już
   stoi, zostaje; znika dopiero, gdy Play odpowie, że aktualizacji nie ma.
5. Sprawdza tylko wersja release na Androidzie.

## Rozważane opcje

- **Google Play In-App Updates** (wybrana): sklep sam wie, co gracz może zainstalować; bez zmian na serwerze
  i w pipeline.
- **Minimalna wersja z serwera albo ustawiana przez pipeline** (odrzucona): zablokowałaby graczy, zanim ich ścieżka
  dostanie wydanie.

## Konsekwencje

- Działa od pierwszego wydania z tym kodem. Wersję 0.1.0 trzeba zaktualizować ręcznie.
- To blokada po stronie klienta: zmodyfikowana aplikacja i APK spoza sklepu ją ominą, więc nie jest
  zabezpieczeniem. Serwer dalej waliduje wszystko sam.
- Serwer nie odrzuca starych wersji. Przy zmianie protokołu minimalna wersja na serwerze może być uzupełnieniem.
- Każde wydanie blokuje graczy do czasu instalacji, także przy drobnej poprawce.
- Gdy Play widzi nową wersję, ale nie otwiera aktualizacji w aplikacji (np. brak miejsca), gra zostaje zablokowana,
  a „Update” prowadzi na stronę gry w sklepie.
- Jedna nowa zależność: `in_app_update`. Serwer, protokół i dane graczy bez zmian.
- iOS nie ma odpowiednika tego API i wymaga osobnej decyzji.

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz „Aktualizacje” w stosie.
- `docs/WYDANIE.md`: sekcja „Wymuszona aktualizacja”.
- `README.md`, `AGENTS.md`.
