# ADR 0025: Motywy całej gry

- **Status:** przyjęty
- **Data:** 2026-12-23
- **Issue:** #38

## Kontekst

Kartki ([ADR 0022](0022-sklep-z-kosmetykami.md), [ADR 0023](0023-plansze-i-style-rysowania.md)) zmieniają tylko
planszę meczu. Reszta ekranów (menu, sklep, profil, ranking, grupy, turniej, ustawienia) zawsze jest zeszytem:
kartka w kratkę, margines i odręczny font. Właściciel chce, żeby cała gra mogła wyglądać inaczej.

ADR 0023 odrzucił ciemne plansze, bo niebieski i czerwony tusz są na nich nieczytelne. Tutaj wprowadzamy takie
kolory graczy, ale tylko w ramach motywu, który wybiera gracz.

## Decyzja

- **Motywy:** nowa grupa „Themes”, w sklepie jako zakładka Themes. Są dwa:
  - **Notebook**: darmowy, domyślny, wygląda jak dotąd.
  - **Chalkboard**: płatny, z podpisem „Coming soon” do czasu płatności (#34).
  - Następny w kolejności jest **Wood** (drewno), w osobnym PR.
- **Zakres motywu:** motyw zmienia tylko materiał, czyli tło i kolory wszystkich ekranów. Układ, kształty przycisków
  i ramek, ikony, twarze botów, awatary, emotki i font zostają te same.
- **Kolory graczy:** gracz jest zawsze niebieski, rywal czerwony, w odcieniach motywu. Na tablicy to błękitna
  i koralowa kreda.
- **Kontrast:** tekst ma co najmniej 4,5:1 do tła w każdym motywie. Test pilnuje tego w każdym motywie.
- **Kartki:** działają tylko w motywie Notebook. Wybrana kartka jest pamiętana, więc po powrocie do Notebooka wraca.
- **Style rysowania** działają w każdym motywie.
- **Widoczność:** motyw widzi tylko jego właściciel. Rywal dalej widzi awatar, emotki i styl rysowania.
- **Podgląd:** dotknięcie motywu w sklepie otwiera podgląd menu i planszy, także bez posiadania. Podgląd niczego
  nie zapisuje. Posiadany motyw włącza się w sklepie albo w profilu, w sekcji „Your theme”.
- **Sprzedaż w zestawie:** motyw oraz 6 awatarów i 6 emotek w jego stylu. Awatary i emotki z zestawu można używać
  w dowolnym motywie: szkolne do tablicy, leśne do drewna. Awatary i emotki dojdą osobnym PR.
- **Relacja:** ADR uzupełnia [ADR 0022](0022-sklep-z-kosmetykami.md) i [ADR 0023](0023-plansze-i-style-rysowania.md).
  Zmienia z nich tylko to, że jasne plansze obowiązują w motywie Notebook, a inne motywy mają własne kolory.

## Rozważane opcje

- **Zmiana samej planszy** (odrzucona): reszta gry dalej wyglądałaby jak zeszyt.
- **Inny układ i kształty w motywie**, np. przyciski jak przybite deski (odrzucona): właściciel chce tych samych
  elementów na innym tle.
- **Ciemna kartka wśród Boards ze zwykłym tuszem** (odrzucona): nieczytelna, zob. [ADR 0023](0023-plansze-i-style-rysowania.md).
- **Motyw widoczny dla rywala** (odrzucona): motyw to ustawienie własnego ekranu, a rywal nie ogląda tego ekranu.

## Konsekwencje

- Serwer: pole `theme` w `get_cosmetics` i `update_cosmetics`. Posiadanie zapisuje się jako `theme:<nazwa>`.
  Motyw nie trafia do `PHASE`. Nazwy płatnych motywów są w `PAID_THEMES`.
- Zmodyfikowany klient może pokazać sobie płatny motyw u siebie, ale serwer go nie zapisze.
- Starszy serwer bez pola `theme` daje Notebook.
- Klient: paleta w `client/lib/ui/palette.dart` (`context.palette`), tło w `client/lib/ui/surface.dart`. Nowy kolor
  w interfejsie dodaje się do palety, nie na stałe w widgecie. Nowy motyw to wartość `GameTheme`, paleta, tło
  i nazwa w `PAID_THEMES` na serwerze.
- Nowe dane gracza: wybrany motyw. Widzi go tylko serwer i sam gracz. Znika razem z kontem.
- Zasady gry i prototyp bez zmian.
- Do sprawdzenia na telefonie: płynność i ikony paska systemowego w Chalkboard. Test automatyczny nie zastąpi tego.

## Dotknięte dokumenty

- `docs/02-architektura.md`: pole `theme` w RPC kosmetyków.
- `docs/03-monetyzacja.md`: wiersz „Motyw gry” w tabeli kosmetyków; przy Kartce „tylko w motywie Notebook”.
- `docs/04-roadmapa.md`: etap 6.
- `docs/adr/0023-plansze-i-style-rysowania.md`: przy „Ciemne plansze” odnotowana zmiana przez ADR 0025.
- `AGENTS.md`, `README.md`: mapa plików, status.
