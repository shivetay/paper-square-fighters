# ADR 0027: Raporty awarii w Crashlytics, statystyki z własnego serwera

- **Status:** przyjęty
- **Data:** 2026-12-24
- **Issue:** #27, #31

## Kontekst

Przed testami z graczami i betą trzeba wiedzieć, czy gra się nie psuje i czy gracze wracają (próg projektu:
D1 > 35%, `docs/03-monetyzacja.md`). Architektura zakładała Firebase Analytics i Crashlytics. Mecze online
prowadzi jednak serwer, więc większość potrzebnych liczb już przez niego przechodzi. Gra jest od 13 lat,
a formularz zgody z [ADR 0018](0018-zgoda-na-reklamy.md) dotyczy tylko reklam.

## Decyzja

- **Raporty awarii:** Firebase Crashlytics w kliencie, także dla błędów Darta, które nie zamykają aplikacji.
- **Zgoda:** gra pyta raz, a w ustawieniach jest przełącznik. Bez zgody Crashlytics nic nie wysyła.
- **Treść raportu:** błąd, wersja gry, model telefonu, tryb i ekran. Bez nicku, ID konta i tokenów.
- **Skąd:** tylko z wersji release na Androidzie. Debug, przeglądarka i iOS nie mają ani raportów, ani pytania.
- **Kiedy gra pyta:** raz, w menu po pierwszym rozegranym meczu. Zamknięcie okna bez wyboru to odmowa.
- **Przed zgodą Firebase nie startuje.** Raporty sprzed zgody i zostawione po jej wycofaniu są kasowane.
- **Bez treści wyjątków:** raport ma typ błędu i stos, bo treść może zawierać adres z tokenem sesji.
- **Bez liczenia sesji** (`firebase_sessions_enabled=false`): SDK nie wysyła osobnych zdarzeń o sesjach.
- **Statystyki:** liczy je nasz serwer. Firebase Analytics nie dodajemy.
- **Dane gracza:** przy koncie zapisujemy tylko dni aktywności. Znikają razem z kontem.
- **Reszta to dzienne sumy** bez powiązania z graczem:
  - mecze na gracza i kolejny mecz w ciągu 2 minut,
  - udział trybów Moment, Szał i Combo,
  - czas szukania rywala i udział meczów z botem,
  - długość meczu, nokauty, remisy i rozkład ocen tapu,
  - rozłączenia, walkowery i niepotwierdzone mecze.
- **D1 i D7** liczymy z dni aktywności, łącznie i według trybu.
- **Kolejność:** najpierw Crashlytics, przed testami z graczami. Statystyki przed betą.

## Rozważane opcje

- **Crashlytics i statystyki z serwera** (wybrana): dobre raporty awarii i liczby, których klient nie zafałszuje,
  bez kolejnego SDK śledzącego.
- **Firebase Analytics i Crashlytics** (odrzucona): gotowe wykresy, ale SDK śledzi także graczy od 13 lat,
  a dane o meczach i tak są na serwerze.
- **Sentry** (odrzucona): działa też w przeglądarce, ale darmowy plan ma limity, a gra jest na telefony.
- **Tylko Google Play Console** (odrzucona): nie pokazuje błędów Darta, które nie zamykają aplikacji.

## Konsekwencje

- Nowe zależności klienta: `firebase_core` i `firebase_crashlytics`. Projekt Firebase zakłada właściciel.
- **BoM Firebase jest przypięty do 35.1.0** (`client/android/build.gradle.kts`). Crashlytics od 21.1.0 umie wysłać
  na Androidzie 17+ zrzut pamięci, a w nim token sesji. Przed podniesieniem wersji trzeba sprawdzić, czy da się to
  wyłączyć w aplikacji.
- SDK dokłada do raportu własne dane: losowe identyfikatory instalacji i sesji oraz dane techniczne telefonu.
- Bez liczenia sesji konsola nie pokaże odsetka graczy bez awarii.
- Błędy sprzed startu Fluttera nie trafią do raportów, bo Firebase rusza dopiero z kodu Darta.
- Crashlytics nie działa w przeglądarce, więc wersja webowa go pomija.
- Serwer nie widzi treningu offline ani kliknięć w menu. Długości sesji na razie nie mierzymy, bo zna ją
  tylko w przybliżeniu.
- Raport ze statystyk musimy zrobić sami (#31). Dostęp ma tylko właściciel, nie klient gry.
- `delete_account` musi kasować dni aktywności.
- Przed wydaniem trzeba uzupełnić politykę prywatności i formularz bezpieczeństwa danych w Google Play.
- Do ustalenia przy wdrożeniu: jak długo trzymamy dni aktywności.

## Dotknięte dokumenty

- `docs/02-architektura.md`: tabela „Stack”.
- `docs/04-roadmapa.md`: etapy 1 i 4.
