# ADR 0034: Dodatkowe miejsca w grupie za reklamę albo na stałe za pieniądze

- **Status:** przyjęty
- **Data:** 2026-12-28
- **Issue:** brak

## Kontekst

Grupa ma 10 miejsc ([ADR 0014](0014-grupy-graczy.md)). Właściciel chce, żeby gracze mogli ją powiększyć: na dobę za
obejrzenie reklamy albo na stałe za pieniądze. Większa grupa zmienia tylko tabelę tej grupy, nie ranking globalny ani mecz,
więc nie łamie zasady uczciwości. Serwer pobiera dziś najwyżej 100 członków grupy naraz.

## Decyzja

- **Za reklamę:** każda obejrzana reklama dodaje 2 miejsca na 24 godziny od jej obejrzenia. Liczba reklam nie ma limitu,
  a każda para miejsc wygasa osobno.
- **Na stałe:** pakiet 6 miejsc za 4,99 zł, do kupienia wiele razy.
- **Górna granica to 100 graczy w grupie**, razem z miejscami za reklamy. Przy niej gra nie proponuje kolejnych miejsc.
- **Miejsca może dodać każdy członek, a należą do grupy.** Zostają, gdy ta osoba odejdzie, a znikają ze skasowaną
  grupą. Gra mówi o tym przed zakupem.
- **Po wygaśnięciu nikt nie wypada** i nie traci punktów. Grupa nie przyjmuje nowych osób, dopóki nie zejdzie do limitu.
- **Zwrot pieniędzy** zmniejsza limit o ten pakiet, a obecni członkowie zostają na tej samej zasadzie.
- **Turniej nadal ma do 10 graczy**, także w większej grupie.
- **Nagrodę przyznaje tylko serwer:** reklamę potwierdza podpisane wywołanie od Google (SSV), a zakup walidacja w Nakamie
  ([ADR 0004](0004-platnosci-sklepy-i-reklamy-ssv.md)). Jedno obejrzenie i jeden zakup liczą się raz.
- **Kolejność:** najpierw „Bez reklam” ([ADR 0033](0033-zakup-bez-reklam.md)), potem miejsca na stałe, na końcu za reklamę.

## Rozważane opcje

- **Jedna reklama naraz, kolejna tylko przedłuża czas** (odrzucona przez właściciela): grupa ma móc urosnąć bardziej.
- **Usuwanie ostatnio dodanych po 24 godzinach** (odrzucona): wyjście z grupy kasuje punkty gracza.
- **Miejsca bez górnej granicy** (odrzucona): lista członków i tabela pobierają do 100 osób.

## Konsekwencje

- Miejsce zajęte w ciągu 24 godzin działa w praktyce, dopóki gracz nie odejdzie. Kto obejrzy kilka reklam i od razu
  zaprosi graczy, nie potrzebuje pakietu, więc sprzedaż pakietów może być mała. Do sprawdzenia w testach.
- Pierwsza reklama nagradzana w grze: nowa jednostka AdMob i publiczny adres na serwerze, który sprawdza podpis Google.
- „Bez reklam” nie wyłącza tej reklamy, bo gracz sam ją wybiera.
- Limit grupy przestaje być stałą. Serwer liczy go z miejsc stałych i niewygasłych, a klient dostaje gotową liczbę.
- Regulamin musi opisać miejsca, ich czas i skasowanie grupy.

## Dotknięte dokumenty

- `docs/02-architektura.md`: limit grupy (planowana zmiana).
- `docs/03-monetyzacja.md`: źródła, ceny i reklamy nagradzane.
- `docs/04-roadmapa.md`: etap 5.
- `docs/adr/0014-grupy-graczy.md`, `docs/adr/0015-turniej-w-grupie.md`: status.
