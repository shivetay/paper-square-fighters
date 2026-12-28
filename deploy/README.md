# Serwery na VPS

Decyzje: [ADR 0001](../docs/adr/0001-hosting-hostinger-vps.md) (hosting) i
[ADR 0002](../docs/adr/0002-bezpieczenstwo-postgres-i-sekretow.md) (baza i sekrety),
[ADR 0030](../docs/adr/0030-kopie-zapasowe.md) (kopie zapasowe),
[ADR 0032](../docs/adr/0032-alarmy-serwera.md) (alarmy).

| | Produkcja | Testy (debug APK) |
|---|---|---|
| Adres | `api.paperfighters.com` | `test.paperfighters.com` |
| Stary adres, wbudowany we wcześniejsze wersje gry | `srv2295927.hstgr.cloud` | `test.179-198-203-150.sslip.io` |
| Katalog na VPS | `/opt/paper-square-fighters` | `/opt/paper-square-fighters-test` |
| Konsola Nakamy (tylko `127.0.0.1`) | 7351 | 7361 |

Każdy serwer ma własną bazę, sekrety i sieci Dockera. Wspólny jest tylko Caddy (`/opt/caddy`), który daje
HTTPS na porcie 443 i wystawia stronę gry `paperfighters.com` (repo `paper-fighters-lp`). DNS domeny jest
w Hostingerze.

## Wdrożenie

W Git Bash, najpierw testy, potem produkcja:

```bash
PSF_VPS=root@adres deploy/deploy.sh test
```

`deploy.sh prod` wdraża produkcję, a `deploy.sh caddy` zmiany w `caddy/`. Te wdrożenia restartują Nakamę albo Caddy
i **przerywają trwające mecze**. `deploy.sh site` buduje i podmienia stronę gry bez restartu; repo strony musi leżeć
obok tego repo albo pod ścieżką z `PSF_SITE`. Nowy VPS: najpierw `test` i `prod` (tworzą sieci), potem `site` i `caddy`.

## Sekrety

`init-env.sh` losuje je na serwerze przy pierwszym wdrożeniu i zapisuje w `.env` oraz `nakama.yml` (dostęp
tylko root). Kolejne wdrożenia ich nie zmieniają, więc nowe ustawienie w `nakama.yml` dopisuje się na
serwerze ręcznie. Do aplikacji trafia tylko `SERVER_KEY` ([WYDANIE](../docs/WYDANIE.md)).

Konsola przez tunel, login i hasło w `.env` (`CONSOLE_USER`, `CONSOLE_PASSWORD`):

```bash
ssh -L 7361:127.0.0.1:7361 root@adres
```

Identyfikatory klientów Google są publiczne: `deploy.sh` wpisuje je do `.env` przy każdym wdrożeniu. Pusta lista
wyłącza logowanie Google.

## Zakupy w Google Play

Zakupy „Bez reklam” ([ADR 0033](../docs/adr/0033-zakup-bez-reklam.md)), miejsca w grupie
([ADR 0034](../docs/adr/0034-dodatkowe-miejsca-w-grupie.md)) i pakiety stylistyczne
([ADR 0036](../docs/adr/0036-pakiety-stylistyczne.md)) działają dopiero z plikiem `iap.yml`. Pusty plik (tak
tworzy go `init-env.sh`) wyłącza zakupy: gra pokazuje „Coming soon”. Serwer testowy zostaje bez
zakupów: debug APK ma inną nazwę paczki niż aplikacja w sklepie.

1. **Play Console:** profil płatności, a w aplikacji `com.papersquare.paper_square_fighters` jednorazowe produkty o ID
   `remove_ads`, `group_places_6` i 8 pakietów z tabeli niżej, z cenami. Produkt musi być aktywny, a wersja gry z zakupami wgrana co najmniej na test
   wewnętrzny. Przy `group_places_6` nie włączaj zakupu wielu sztuk naraz: serwer odrzuca taki zakup. Ten produkt
   i pakiety aktywuj dopiero, gdy serwer z ich obsługą działa na produkcji. Inaczej gracz zapłaci, a serwer odrzuci zakup.

   | ID pakietu | Zawartość | Cena |
   |---|---|---|
   | `style_emotes` | 6 emotek | 2,99 zł |
   | `style_avatars` | 14 awatarów | 6,99 zł |
   | `style_boards` | 9 kartek | 7,99 zł |
   | `theme_chalkboard`, `theme_wood`, `theme_brick` | po jednym motywie | po 9,99 zł |
   | `style_pens` | 6 stylów rysowania | 14,99 zł |
   | `style_themes` | 3 motywy | 19,99 zł |

   Pakiety to zakupy jednorazowe na stałe. Gra bierze ceny ze sklepu. Przed ich aktywacją Regulamin na stronie gry musi
   opisywać pakiety.
2. **Google Cloud:** włącz *Google Play Android Developer API* i *Cloud Pub/Sub API*, utwórz konto usługi i jego klucz JSON.
   W Play Console (*Użytkownicy i uprawnienia*) zaproś adres tego konta z dostępem tylko do tej aplikacji: podgląd
   danych finansowych oraz zarządzanie zamówieniami i subskrypcjami. Google może wdrażać uprawnienia do doby.
3. **Na VPS** wpisz do `/opt/paper-square-fighters/iap.yml` (600, tylko root; nigdy do repo ani czatu). `private_key` skopiuj z pliku
   JSON razem z cudzysłowami i znakami `\n`, a końcówkę adresu wylosuj przez `openssl rand -hex 32`:

   ```yaml
   iap:
     google:
       client_email: "...@....iam.gserviceaccount.com"
       private_key: "-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
       notifications_endpoint_id: "64 znaki szesnastkowe"
   ```

   Potem `docker compose up -d --force-recreate nakama` (przerywa mecze) i skasuj plik JSON ze swojego komputera.
4. **Zwroty (Pub/Sub):** utwórz temat, nadaj na nim rolę *Pub/Sub Publisher* kontu
   `google-play-developer-notifications@system.gserviceaccount.com`, dodaj subskrypcję typu *push* na adres
   `https://api.paperfighters.com/v2/console/google/notifications/KOŃCÓWKA`. W Play Console (*Konfiguracja zarabiania*) wpisz
   temat, włącz powiadomienia o wszystkich zdarzeniach, także o zakupach jednorazowych i unieważnionych, i wyślij testowe.
5. **Próba** na koncie z listy testerów licencji: zakup, restart gry, przywrócenie na drugim telefonie, zwrot. Miejsca w grupie: dwa
   zakupy z rzędu, zamknięcie gry tuż po zapłacie, zakup dla grupy skasowanej w trakcie, zwrot. Pakiety: zakup awatarów i motywu,
   zestaw motywów, przywrócenie na drugim telefonie, zwrot pakietu z używanym awatarem,
   a także zakup, usunięcie konta, zwrot i „Restore purchases” na nowym profilu (serwer ma odmówić).

Nakama odbiera powiadomienia na porcie konsoli. Caddy przepuszcza tylko `POST` na dokładny adres z 64 znakami, reszta konsoli
zostaje za tunelem. Końcówka jest jedyną ochroną tego adresu, a Nakama wypisuje ją w logu przy starcie, więc logów nie
pokazuj nikomu. Kto ją zna, mógłby zgłosić fałszywy zwrot, ale musiałby też znać token zakupu. Po wycieku wylosuj nową
w `iap.yml` i w subskrypcji. Przy błędzie połączenia z Google Nakama może też wypisać w logu token zakupu.

## Zabezpieczenia VPS

SSH tylko kluczem (`/etc/ssh/sshd_config.d/00-hardening.conf`), ufw przepuszcza 22, 80 i 443, aktualizacje
bezpieczeństwa są automatyczne. Porty publikowane przez Dockera omijają ufw, więc nowe wiąż z `127.0.0.1`.

## Kopie zapasowe

Co noc o 4:00 `backup.sh` szyfruje bazę produkcyjną, `.env` i `nakama.yml` i wysyła je do Cloudflare R2. Kopie
znikają po 30 dniach. Serwer testowy nie ma kopii. Dziennik na VPS: `journalctl -u psf-backup`.

### Uruchomienie (raz)

1. **Polityka prywatności** na stronie gry musi już wymieniać Cloudflare i 30 dni.
2. **Klucz**, na swoim komputerze i poza repo: `winget install FiloSottile.age`, potem `age-keygen -pq=false -o psf-backup.key`
   (`age` na VPS nie zna nowszych kluczy `age1pq`).
   Plik zapisz w menedżerze haseł i w drugim miejscu poza VPS. **Bez niego kopii nie da się odczytać.**
3. **Cloudflare R2:** prywatny bucket `psf-backup` z jurysdykcją EU. W ustawieniach bucketu:
   - reguła blokady (*bucket lock*) na 29 dni: świeżej kopii nie skasuje nawet ktoś z dostępem do VPS,
   - reguła cyklu życia (*lifecycle*): usuwanie po 30 dniach,
   - token API *Object Read & Write* ograniczony do tego bucketu.
4. **healthchecks.io:** check z okresem 1 dzień i tolerancją 2 godziny, powiadomienia na e-mail.
5. **Na VPS** plik `/opt/paper-square-fighters/backup.env` (tylko tam, nigdy w repo):

   ```bash
   AGE_RECIPIENT=age1...            # klucz publiczny, wypisuje go age-keygen
   BACKUP_TARGET=r2:psf-backup
   PING_URL=https://hc-ping.com/...
   RCLONE_CONFIG_R2_TYPE=s3
   RCLONE_CONFIG_R2_PROVIDER=Cloudflare
   RCLONE_CONFIG_R2_ENDPOINT=https://ID_KONTA.eu.r2.cloudflarestorage.com
   RCLONE_CONFIG_R2_ACCESS_KEY_ID=...
   RCLONE_CONFIG_R2_SECRET_ACCESS_KEY=...
   RCLONE_CONFIG_R2_NO_CHECK_BUCKET=true
   ```

6. `PSF_VPS=root@adres deploy/deploy.sh backup` instaluje `age` i `rclone`, włącza nocną kopię i od razu robi pierwszą.

### Test odtworzenia

Po uruchomieniu kopii, przed każdym wydaniem i co kwartał:

```bash
PSF_VPS=root@adres deploy/deploy.sh restore-test /sciezka/psf-backup.key
```

Najnowsza kopia trafia do tymczasowej bazy na VPS, która po sprawdzeniu znika. Działająca gra pozostaje bez zmian,
a klucz nie zapisuje się na serwerze.

### Odtworzenie po awarii

**Kasuje obecną bazę produkcyjną.** Na nowym VPS:

1. Pobierz najnowszy plik z panelu R2 i rozpakuj u siebie: `age -d -i psf-backup.key -o kopia.tar PLIK.tar.age`,
   potem `tar xf kopia.tar`.
2. Skopiuj `.env` i `nakama.yml` do `/opt/paper-square-fighters` (katalog 700, pliki 600), a `nakama.dump` obok.
   Dopiero potem `deploy.sh prod`: zachowa stare sekrety, więc wydane aplikacje połączą się z nowym serwerem.
3. Na VPS, w `/opt/paper-square-fighters`:

   ```bash
   docker compose stop nakama
   docker compose exec -T postgres psql -U postgres -v ON_ERROR_STOP=1 -c 'DROP DATABASE nakama' \
     -c 'CREATE DATABASE nakama OWNER nakama' -c 'REVOKE ALL ON DATABASE nakama FROM PUBLIC' </dev/null
   docker compose exec -T postgres pg_restore -U postgres -d nakama --exit-on-error <nakama.dump
   docker compose start nakama
   rm nakama.dump
   ```

4. Przywróć DNS, `deploy.sh site` i `caddy`, utwórz `backup.env` i `monitor.env`, wypełnij `iap.yml` (nie ma go w kopii), uruchom `deploy.sh backup` i `monitor`. Skasuj rozpakowane pliki
   na swoim komputerze.

Wraca stan z 4:00: późniejsze mecze przepadają, a konta usunięte później wracają. Jeśli stara baza jest jeszcze
czytelna, sprawdź, których kont już w niej nie ma, i usuń je ponownie.

## Ranking bez zerowania na koniec 2026

Wykonane 2026-12-28 na obu serwerach. Potrzebne ponownie tylko po odtworzeniu starszej kopii, **przed 31.12.2026 23:00 UTC** ([ADR 0035](../docs/adr/0035-ranking-bez-zerowania-2026.md)). Zatrzymuje Nakamę
na kilkanaście sekund i **przerywa trwające mecze**. Nie wgrywa nowego modułu. W Git Bash, z katalogu repo:

```bash
ssh root@adres 'cd /opt/paper-square-fighters && docker compose stop nakama &&
  { docker compose exec -T postgres psql -U postgres -d nakama -v ON_ERROR_STOP=1; docker compose start nakama </dev/null; }' \
  <deploy/ranking-2026.sql
```

Wynik ma pokazać przy każdej tablicy harmonogram `0 23 31 12 * 2027-2099`, a przy wynikach termin 2027-12-31.
Serwer testowy: to samo w `/opt/paper-square-fighters-test`.

## Alarmy

Dwa alarmy produkcji w healthchecks.io. Każdy zgłasza, że jest dobrze, a powiadomienie wysyła brak zgłoszenia:

- **PSF: gracze:** Worker w Cloudflare co minutę sprawdza z zewnątrz, czy serwer gry odpowiada.
- **PSF: VPS:** `monitor.sh` co 5 minut sprawdza kontenery, bazę, dysk, RAM, procesor i certyfikat. Treść problemu jest
  w szczegółach zgłoszenia w healthchecks.io, a dziennik na VPS: `journalctl -u psf-monitor`.

### Uruchomienie (raz)

1. **healthchecks.io**, dwa checki z powiadomieniem na e-mail (zakładka *Integrations*):

   | Nazwa | Period | Grace |
   |---|---|---|
   | PSF: gracze | 1 minuta | 2 minuty |
   | PSF: VPS | 5 minut | 10 minut |

   Włącz też przypomnienia o trwającym alarmie: *Account Settings → Email Reports*.
2. **Na VPS** plik `/opt/paper-square-fighters/monitor.env` z jedną linią `PING_URL=https://hc-ping.com/...` checku
   „PSF: VPS” (tylko tam, nigdy w repo). Potem `PSF_VPS=root@adres deploy/deploy.sh monitor`.
3. **Cloudflare**. Konto musi mieć subdomenę `workers.dev` (nasze ma `paperfighters.workers.dev`), bo bez niej harmonogram
   się nie ustawi. Na nowym koncie zakłada ją pierwsze otwarcie zakładki *Workers* w panelu. Worker i tak nie ma publicznego
   adresu. Potem w `deploy/monitoring/worker`; pierwsze polecenie zapyta o adres checku „PSF: gracze”:

   ```bash
   npx wrangler@4.177.0 secret put PING_URL
   npx wrangler@4.177.0 deploy
   ```

   Harmonogram rusza do 15 minut po wdrożeniu.
4. **Próba:** w healthchecks.io wyślij testowy e-mail (*Integrations*), sprawdź też spam i to, że oba checki są zielone.

Przed przerwą dłuższą niż 3 minuty (np. restart VPS) wstrzymaj oba checki przyciskiem *Pause*. Wznowi je pierwsze zgłoszenie,
więc przy dłuższej przerwie zaznacz też w *Filtering Rules* ignorowanie zgłoszeń wstrzymanego checku i wznów go ręcznie.

### Po alarmie

1. Otwórz `https://api.paperfighters.com/healthcheck`. Odpowiedź `{}` oznacza, że gra działa.
2. VPS nie odpowiada po SSH: sprawdź jego stan w panelu Hostingera i tam go zrestartuj.
3. SSH działa: w `/opt/paper-square-fighters` sprawdź `docker compose ps` i `docker compose logs --tail 100`, a dla Caddy
   to samo w `/opt/caddy`.
4. Baza jest uszkodzona: „Odtworzenie po awarii” wyżej.

## Czego brakuje przed prawdziwymi graczami

- Szyfrowanie dysku (ADR 0002).
