# ADR 0029: Wyzwanie przez link: pokój z kodem na 24 godziny

- **Status:** przyjęty
- **Data:** 2026-12-25
- **Issue:** #23

## Kontekst

Gracz ma móc wysłać znajomemu link i zagrać z nim 1 na 1. Dziś zostają kody grup i zaproszenia po nicku,
czyli droga przez kilka ekranów.

Na serwerze jest nieużywane RPC `create_challenge`: od razu tworzy mecz i wpuszcza każdego, kto zna jego
identyfikator. Do linków się nie nadaje. Mecz w poczekalni znika po 5 s rozłączenia gracza, a wysłanie linku
wymaga przejścia do komunikatora. Nie ma też limitu tworzenia meczów.

Domena `paperfighters.com` działa ([ADR 0001](0001-hosting-hostinger-vps.md)), ale nie ma strony `/c/<kod>` ani
`assetlinks.json`.

## Decyzja

**Nazwa i link**

- Gra zostaje przy nazwie „Paper Square Fighters”, a link ma postać `https://paperfighters.com/c/<kod>`.
- Kod ma format kodu grupy: 8 znaków bez 0/O i 1/I ([ADR 0014](0014-grupy-graczy.md)).

**Pokój**

- Link prowadzi do **pokoju**, nie do meczu. Serwer tworzy mecz dopiero, gdy obaj gracze są w pokoju,
  i wpuszcza do niego tylko tych dwóch.
- Pokój działa **24 godziny** od utworzenia. Gracz ma jeden aktywny; nowy link unieważnia stary.
- **Obecność:** ekran pokoju odpytuje serwer co 2 s, a obecność wygasa po 5 s bez odpytania. Aplikacja w tle
  się nie liczy.
- **Miejsce** zajmuje start meczu, nie otwarcie linku: gra pierwsza osoba, która jest w pokoju razem z autorem.
  Pozostali widzą, że pokój jest zajęty. Para zostaje przypisana do wygaśnięcia pokoju.
- **Start** od razu od odliczania, bez potwierdzenia ([ADR 0006](0006-potwierdzenie-gotowosci-przed-meczem.md)).
- **Rewanż:** „Rematch” zamiast „Next match” wraca do pokoju. Mecz rusza, gdy nacisną go obaj. Nie wydłuża
  ważności pokoju.

**Zasady meczu**

- Tryb wybiera autor przed wysłaniem linku. Mecz nie daje punktów ([ADR 0011](0011-ranking-punktowy-roczny.md))
  i nie kosztuje energii ([ADR 0017](0017-energia.md)).
- Nowy gracz gra ze znajomym od razu, bez rozgrzewki z botem. Karteczki z zasadami widzi przed meczem
  ([ADR 0028](0028-samouczek-dwa-mecze-z-botem.md)).

**Aplikacja**

- Przycisk „Challenge a friend” stoi pod „Quick match”. Otwiera ekran z trybem, „Send link” i „Have a code?”.
- Gdy znajomy czeka, a autor jest w menu, przycisk pokazuje „Challenge · <nick> is waiting”. Menu sprawdza to po
  otwarciu, po powrocie do aplikacji i co 5 s, tylko przy aktywnym pokoju.
- Znajomy bez autora w pokoju widzi, na kogo czeka, i może zagrać z botem.
- Link kliknięty w trakcie meczu otwiera pokój po meczu. Szukanie rywala przerywa.
- Wiadomość: „Think you can beat me? 40 seconds, one tap: <link>”. Wysyła ją systemowe okno udostępniania.
- Nowa zależność: `share_plus`. Linki obsługuje sam Flutter.

**Strona i platformy**

- Bez zainstalowanej gry link otwiera stronę z kodem, przyciskiem do Google Play i instrukcją: po instalacji
  otwórz link ponownie albo wpisz kod. Strona jest po angielsku, z krótką instrukcją także po polsku.
- Najpierw Android, iOS później. Debug APK nie otwiera linków (inny serwer i identyfikator); kod wpisuje się w nim
  ręcznie.

**Nadużycia**

- Najwyżej 10 nowych pokoi na godzinę na gracza.
- Gdy jeden z graczy zablokował drugiego, wejście daje ten sam komunikat co nieważny link.
- Serwer bierze tożsamość z sesji. Strona nie pokazuje nicku ani innych danych autora.

## Rozważane opcje

- **Pokój z kodem** (wybrana): wyjście do komunikatora niczego nie psuje, a znajomy może przyjść później.
- **Link do gotowego meczu** (odrzucona): mecz znika, zanim autor wróci z komunikatora.
- **Rozgrzewka z botem przed wyzwaniem** (odrzucona): dwa mecze czekania to moment, w którym zaproszony odejdzie.
- **Kod przeniesiony automatycznie przez instalację** (odłożona): wymaga kolejnej zależności.
- **Limit prób kodu** (odrzucona): 40 losowych bitów, a nowe konto i tak omija limit, jak w ADR 0014.

## Konsekwencje

- **Największe ryzyko:** bez push (#24) autor poza grą nie wie, że znajomy czeka, więc para może się rozminąć.
- Osoba spoza testów nie zainstaluje gry z linku, dopóki gra nie ma otwartego testu albo publicznego wydania.
- Serwer: nowe RPC pokoju i jego stan w storage bez dostępu dla klienta. `create_challenge` znika. Usunięcie konta
  kasuje pokój gracza. Pętla i zasady meczu się nie zmieniają.
- Strona (repo `paper-fighters-lp`) i Caddy: `/c/<kod>` oraz `/.well-known/assetlinks.json` z odciskiem klucza
  podpisu z Play Console, bez przekierowań.
- Otwieranie linków da się sprawdzić dopiero w wersji zainstalowanej z Google Play.
- Przed wydaniem globalnym nazwę trzeba sprawdzić w bazach znaków towarowych EUIPO i UPRP.
- Poza zakresem: push (#24), wyzwania w grupie (#80), bilans ze znajomym (#25), iOS, automatyczne dodawanie do
  znajomych.

## Dotknięte dokumenty

- `docs/01-koncepcja.md`: wiersz „Wyzwanie” w tabeli.
- `docs/02-architektura.md`: kto wchodzi do meczu, sekcja „Grupy, znajomi i wyzwania”, koszt domeny.
- `docs/04-roadmapa.md`: etap 3, etap 6 i otwarte pytania.
