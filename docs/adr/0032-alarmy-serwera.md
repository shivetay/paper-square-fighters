# ADR 0032: Alarmy o awarii serwera przez healthchecks.io

- **Status:** przyjęty
- **Data:** 2026-12-28
- **Issue:** #21

## Kontekst

O awarii gry nikt by właściciela nie powiadomił. [ADR 0001](0001-hosting-hostinger-vps.md) zakłada metryki Prometheus,
sprawdzanie z zewnątrz i alarmy na procesor, dysk i PostgreSQL. healthchecks.io pilnuje już nocnych kopii
([ADR 0030](0030-kopie-zapasowe.md)).

## Decyzja

Dwa niezależne alarmy, tylko dla produkcji. Oba działają odwrotnie niż zwykle: zgłaszają, że jest dobrze, a alarm
włącza brak zgłoszenia. Awaria samego sprawdzania też jest więc widoczna.

- **Czy gracze się połączą:** Worker w Cloudflare co minutę pyta `api.paperfighters.com/healthcheck`. Alarm po 3 minutach
  bez udanej odpowiedzi. Wykrywa awarię VPS, sieci, DNS, certyfikatu, Caddy i Nakamy.
- **Czy VPS jest zdrowy:** skrypt na VPS co 5 minut. Alarm, gdy:
  - Nakama, PostgreSQL albo Caddy nie działa lub sam się zrestartował,
  - baza nie odpowiada na zapytanie,
  - dysk jest zajęty ponad 80% albo wolne jest poniżej 10% RAM,
  - średnie obciążenie z 15 minut przekracza 80% rdzeni,
  - certyfikat wygasa za mniej niż 14 dni.
- **Drugie sprawdzenie:** skrypt na VPS potwierdza problem po minucie, zanim go zgłosi, więc wdrożenie nie włącza alarmu.
- **Powiadomienia:** e-mail i push na telefon (Telegram albo inna aplikacja obsługiwana przez healthchecks.io).
- **Dane:** poza serwer wychodzi tylko nazwa problemu. Bez danych graczy i logów.

## Rozważane opcje

- **healthchecks.io i Worker** (wybrana): bez nowego dostawcy, oba mieszczą się w darmowych planach.
- **UptimeRobot albo podobny** (odrzucona): kolejne konto i drugie miejsce z alarmami.
- **Harmonogram GitHub Actions** (odrzucona): uruchamia się z opóźnieniem, więc nie nadaje się do sprawdzania co minutę.
- **Sam skrypt na VPS** (odrzucona): nie widzi, czy serwer jest dostępny z internetu.
- **Prometheus i Grafana** (odłożona): potrzebne do wykresów, najwcześniej przy teście obciążeniowym.

## Konsekwencje

- Alarmy tylko powiadamiają. Kontenery wstają same, ale padnięty VPS trzeba naprawić ręcznie.
- healthchecks.io powiadamia przy zmianie stanu. Gdy alarm z VPS już trwa (np. dysk), kolejny problem nie wyśle nowej
  wiadomości. Niedostępną grę zgłosi wtedy osobny alarm z Cloudflare.
- Planowana przerwa dłuższa niż 3 minuty włączy alarm: na ten czas wstrzymuje się go w healthchecks.io.
- Worker zajmuje 1 z 5 harmonogramów darmowego planu Cloudflare.
- Alarm nie sprawdza rozegrania meczu, tylko to, czy serwer i baza odpowiadają.
- Szyfrowanie dysku zostaje w issue #21.

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz Hosting i struktura repozytorium.
- `deploy/README.md`: uruchomienie alarmów i co robić po alarmie.
