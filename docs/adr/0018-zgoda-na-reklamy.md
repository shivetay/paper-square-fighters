# ADR 0018: Zgoda na reklamy przed startem SDK, tylko reklamy niespersonalizowane

- **Status:** przyjęty
- **Data:** 2026-12-22
- **Issue:** #30

## Kontekst

[ADR 0016](0016-reklamy-w-czterech-miejscach.md) wymaga formularza zgody i polityki prywatności, zanim reklamy
trafią do wersji ze sklepu. W UE zgody wymaga też reklama niespersonalizowana, bo SDK zapisuje i czyta dane na
telefonie. Gra jest od 13 lat, a w Polsce samodzielnie zgadza się na przetwarzanie danych osoba od 16 lat.

## Decyzja

- **Zgodę zbiera Google UMP** z pakietu `google_mobile_ads`. Gra pyta Google przy każdym starcie, czy formularz
  jest potrzebny, i dopiero potem uruchamia SDK reklam.
- **Bez wymaganej zgody SDK nie startuje**, a miejsca na banery znikają. Decyduje `canRequestAds()`.
- **Bez sieci** obowiązuje odpowiedź z poprzedniego uruchomienia.
- **Formularz pokazuje się tylko w menu.** Gdy wczyta się, a gracz jest już na innym ekranie, czeka na jego powrót.
- **Reklamy są tylko niespersonalizowane**, także za zgodą gracza.
- **Zmiana zgody:** „Ad privacy” w ustawieniach, widoczne tam, gdzie wymaga tego prawo.
- **„Privacy Policy” i „Terms of Service”** w ustawieniach otwierają w przeglądarce stronę gry
  (repo `paper-fighters-lp`). Adres jest w `client/lib/legal_links.dart`, tymczasowy do czasu kupienia domeny.

## Rozważane opcje

- **Google UMP** (wybrana): certyfikowany przez Google i już obecny w paczce.
- **Własny formularz** (odrzucona): AdMob wymaga w UE certyfikowanej platformy zgód.
- **Reklamy spersonalizowane** (odrzucona na start): wyższe stawki, ale przy graczach 13–15 lat zgoda rodzica.
- **Formularz od razu po wczytaniu** (odrzucona): mógłby zasłonić mecz.
- **Polityka jako tekst w aplikacji** (odrzucona): sklep i tak wymaga publicznego adresu, a dwie wersje by się rozjechały.

## Konsekwencje

- Nowa zależność `url_launcher`, bez nowych uprawnień.
- Nadal tylko build debug. Treść formularza ustawia się w AdMob → Prywatność i wiadomości, osobno dla każdej aplikacji.
- Odmowa w formularzu też jest odpowiedzią: `canRequestAds()` zwraca wtedy `true`, a Google może pokazać reklamy
  ograniczone (bez identyfikatorów reklamowych) albo żadnych. Przed włączeniem reklam w sklepie trzeba wybrać
  to w AdMob i opisać w polityce.
- Zgodę trzyma UMP na telefonie. Serwer gry jej nie zna, więc `delete_account` się nie zmienia.
- Na iOS okno ATT nie jest dodane. Trzeba je rozstrzygnąć razem z resztą iOS (ADR 0016).

## Dotknięte dokumenty

- `docs/02-architektura.md`, `docs/03-monetyzacja.md`, `docs/WYDANIE.md`, `AGENTS.md`, `README.md`.
