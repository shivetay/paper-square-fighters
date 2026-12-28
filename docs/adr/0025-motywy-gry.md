# ADR 0025: Motywy całej gry

- **Status:** przyjęty, uzupełniony przez [ADR 0036](0036-pakiety-stylistyczne.md) (ceny; motyw sprzedawany przed awatarami i emotkami)
- **Data:** 2026-12-23
- **Issue:** #38

## Kontekst

Kartki ([ADR 0022](0022-sklep-z-kosmetykami.md), [ADR 0023](0023-plansze-i-style-rysowania.md)) zmieniają tylko
planszę meczu. Reszta ekranów (menu, sklep, profil, ranking, grupy, turniej, ustawienia) zawsze jest zeszytem:
kartka w kratkę, margines i odręczny font. Właściciel chce, żeby cała gra mogła wyglądać inaczej.

ADR 0023 odrzucił ciemne plansze, bo niebieski i czerwony tusz są na nich nieczytelne. Tutaj wprowadzamy takie
kolory graczy, ale tylko w ramach motywu, który wybiera gracz.

## Decyzja

- **Motywy:** nowa grupa „Themes”, w sklepie jako zakładka Themes. Są cztery:
  - **Notebook**: darmowy, domyślny, wygląda jak dotąd.
  - **Chalkboard** (tablica), **Wood** (drewno) i **Brick wall** (mur, `brick`): płatne, z podpisem „Coming soon”
    do czasu płatności (#34).
- **Zakres motywu:** cała gra wygląda jak z materiału motywu, nie tylko tło. W Wood okna są deskami, a rysunki
  są wyryte. W Chalkboard i Brick wall okna są tabliczkami w drewnianej ramce, a rysunki są kredą. Notebook bez
  zmian. Układ, rozmiary, teksty i sylwetki rysunków (awatary, twarze botów, ikony) są te same w każdym motywie.
  Mały tekst zostaje gładki, a style kratek na planszy (Pens) nie mają faktury.
- **Mechanizm:** materiał to `client/lib/ui/materials.dart`, dostępny przez `palette.material`: okno, podkład
  awatara, wypełnienie, kreska, duży napis i ikona. Widgety nie pytają o motyw. Faktury powstają raz, ze stałego
  ziarna, i są w pamięci.
- **Kolory graczy:** gracz jest zawsze niebieski. Rywal jest czerwony w Notebook, Chalkboard i Wood, a w Brick wall
  żółty, bo czerwień zlewała się z cegłą. Na tablicy to błękitna i koralowa kreda. Na cegle akcje usuwania (konto, gracz
  z grupy) są pomarańczowe, żeby nie myliły się z żółtym rywalem.
- **Plansza na cegle:** pole gry ma ciemniejszą łatę, żeby fugi nie myliły się z kratką.
- **Kontrast:** tekst ma co najmniej 4,5:1 do tła w każdym motywie. Test pilnuje tego w każdym motywie.
- **Kartki:** działają tylko w motywie Notebook. Wybrana kartka jest pamiętana, więc po powrocie do Notebooka wraca.
- **Style rysowania** działają w każdym motywie.
- **Widoczność:** motyw widzi tylko jego właściciel. Rywal dalej widzi awatar, emotki i styl rysowania.
- **Podgląd:** dotknięcie motywu w sklepie otwiera podgląd menu i planszy, także bez posiadania. Podgląd niczego
  nie zapisuje. Posiadany motyw włącza się w sklepie albo w profilu, w sekcji „Your theme”.
- **Sprzedaż w zestawie:** motyw oraz 6 awatarów i 6 emotek w jego stylu. Awatary i emotki z zestawu można używać
  w dowolnym motywie: szkolne do tablicy, leśne do drewna. Awatary i emotki do motywów to następna zmiana, jeszcze
  nie zaczęta.
- **Relacja:** ADR uzupełnia [ADR 0022](0022-sklep-z-kosmetykami.md) i [ADR 0023](0023-plansze-i-style-rysowania.md).
  Zmienia z nich tylko to, że jasne plansze obowiązują w motywie Notebook, a inne motywy mają własne kolory.

## Rozważane opcje

- **Zmiana samej planszy** (odrzucona): reszta gry dalej wyglądałaby jak zeszyt.
- **Inny układ i kształty w motywie**, np. przyciski jak przybite deski (odrzucona): właściciel chce tych samych
  elementów na innym materiale.
- **Ciemna kartka wśród Boards ze zwykłym tuszem** (odrzucona): nieczytelna, zob. [ADR 0023](0023-plansze-i-style-rysowania.md).
- **Motyw widoczny dla rywala** (odrzucona): motyw to ustawienie własnego ekranu, a rywal nie ogląda tego ekranu.

## Konsekwencje

- Serwer: pole `theme` w `get_cosmetics` i `update_cosmetics`. Posiadanie zapisuje się jako `theme:<nazwa>`.
  Motyw nie trafia do `PHASE`. Nazwy płatnych motywów są w `PAID_THEMES`.
- Zmodyfikowany klient może pokazać sobie płatny motyw u siebie, ale serwer go nie zapisze.
- Starszy serwer bez pola `theme` daje Notebook.
- Klient: paleta w `client/lib/ui/palette.dart` (`context.palette`), materiał w `client/lib/ui/materials.dart`,
  tło w `client/lib/ui/surface.dart`. Nowy kolor w interfejsie dodaje się do palety, nie na stałe w widgecie.
  Nowy motyw to wartość `GameTheme`, paleta, materiał, tło i nazwa w `PAID_THEMES` na serwerze.
- Nowe dane gracza: wybrany motyw. Widzi go tylko serwer i sam gracz. Znika razem z kontem.
- Zasady gry i prototyp bez zmian.
- Do sprawdzenia na telefonie: płynność i ikony paska systemowego w płatnych motywach. Test automatyczny nie zastąpi tego.

## Dotknięte dokumenty

- `docs/02-architektura.md`: pole `theme` w RPC kosmetyków.
- `docs/03-monetyzacja.md`: wiersz „Motyw gry” w tabeli kosmetyków; przy Kartce „tylko w motywie Notebook”.
- `docs/04-roadmapa.md`: etap 6.
- `docs/adr/0023-plansze-i-style-rysowania.md`: przy „Ciemne plansze” odnotowana zmiana przez ADR 0025.
- `AGENTS.md`, `README.md`: mapa plików, status.
