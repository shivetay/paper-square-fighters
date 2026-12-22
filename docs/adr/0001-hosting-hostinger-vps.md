# ADR 0001: Hosting serwera gry na VPS Hostinger

- **Status:** proponowany
- **Data:** 2026-12-20
- **Issue:** brak

## Kontekst

`docs/02-architektura.md` zakłada VPS z Dockerem (np. Hetzner), później Heroic Cloud. Właściciel ma już
VPS Hostinger KVM 2 (2 vCPU, 8 GB RAM, 100 GB NVMe, Ubuntu, datacenter w Vilnius na Litwie). Stoi na nim
kontener innej gry (Castle Defender). Przez 7 dni był prawie bezczynny: średnie CPU poniżej 1%, RAM poniżej 1 GB.

Vilnius jest ok. 15–25 ms od Polski. Przy ocenie tapów, gdzie liczy się dziesiątki milisekund, to wystarcza,
bo ocenę liczy serwer względem zegara meczu, a nie względem pingu (zasady w `docs/02-architektura.md`, „Moment w sieci”).

Mecz to 2 graczy, 30–40 s, pętla 10 ticków/s (`TICK_RATE = 10` w `server/src/match.ts`), małe wiadomości JSON.

## Decyzja

1. Serwer gry działa na VPS Hostinger (KVM) w Docker Compose: Nakama, PostgreSQL i Caddy. Caddy daje
   automatyczny HTTPS na porcie 443, z osobną subdomeną dla każdej gry.
2. Testy zamknięte (beta): na istniejącym VPS, jako osobny projekt Compose (własny katalog, własny
   PostgreSQL, własne wolumeny i hasła). Nie ma wspólnej bazy z drugą grą.
3. Wydanie: własny VPS dla tej gry. Na start KVM 2, a w razie potrzeby podniesienie planu w miejscu
   do KVM 4 lub KVM 8. Dzięki temu druga gra nie spowolni pętli meczu i nie poszerzy skutków ewentualnego
   włamania.
4. Region: UE (Vilnius). Gracze spoza Europy wymagają później drugiego regionu z matchmakingiem regionalnym.

### Aktualizacja 2026-12-22

Gra ma własny VPS w Düsseldorfie (Niemcy), bez Castle Defender. Stoją na nim dwa odizolowane serwery: produkcyjny i testowy (dla
debug APK), każdy z własną bazą, sekretami i siecią Dockera. Testowy ma limit CPU i RAM. Wspólny jest tylko
Caddy. Konfiguracja: [deploy/README.md](../../deploy/README.md).

Domena gry to `paperfighters.com`. To samo Caddy wystawia też statyczną stronę gry z polityką prywatności, więc
nie ma osobnego dostawcy hostingu strony. Awaria VPS wyłącza wtedy i grę, i stronę.

### Szacunek pojemności (szacunek, nie pomiar)

- KVM 2 obsłuży kilka setek równoczesnych meczów 1v1, czyli ok. 500–1000+ równoczesnych graczy,
  ok. 5 000–10 000 DAU (szczyt CCU ok. 5–10% DAU).
- Wąskim gardłem jest CPU runtime JS Nakamy, nie RAM ani transfer (plan 8 TB/mies.; mecz to dziesiątki KB).
- Przed wydaniem trzeba to potwierdzić testem obciążeniowym: N botów-klientów grających pełne mecze.
  Test jest osobnym ticketem.

## Rozważane opcje

- **Hostinger VPS** (wybrana): właściciel ma już konto i VPS, dostęp root i Docker, datacenter w UE.
- **Hetzner**: dobry i tani, odrzucony tylko dlatego, że właściciel już korzysta z Hostingera. Pozostaje
  zapasową opcją, gdyby Hostinger nie spełnił wymagań.
- **IQhost.pl**: odrzucony. Sprzedaje hosting współdzielony, nie ma opublikowanej oferty VPS, płatność
  z góry za 1–3 lata, bez gwarancji SLA, a od 1 grudnia 2026 działa u nowego operatora. Tani plan
  współdzielony mógłby co najwyżej hostować stronę www.
- **Serverless (Vercel, Cloud Run)**: odrzucony. Nakama potrzebuje długo żyjących połączeń WebSocket
  i stanowej pętli meczu.
- **Heroic Cloud (zarządzana Nakama)**: później, gdy skala to uzasadni.

## Konsekwencje

- Pojedynczy punkt awarii. Akceptowane na start indie. Później zarządzany PostgreSQL albo standby.
- Restart Nakamy przerywa trwające mecze. Wdrożenia robimy w cichych godzinach. Później krok „draining”:
  najpierw zatrzymanie matchmakingu, potem restart.
- Monitoring: metryki Prometheus z Nakamy, zewnętrzny check dostępności, alerty na CPU, dysk i PostgreSQL.
- Przed wdrożeniem trzeba ujednolicić wersję Nakamy. `docker-compose.yml` przypina 3.25.0, a
  `server/run-local.ps1` i `CLAUDE.md` używają 3.43. Nie zmieniamy `docker-compose.yml` w tym ADR-ze.
- Tickety: test obciążeniowy; produkcyjny `docker-compose` z Caddy (zobacz [ADR 0002](0002-bezpieczenstwo-postgres-i-sekretow.md)).

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz Hosting, koszt VPS, szacunek pojemności; odnośniki do ADR-u.
- `docs/04-roadmapa.md`: w etapie 4 dodany test obciążeniowy przed wydaniem miękkim.
