# Serwery na VPS

Decyzje: [ADR 0001](../docs/adr/0001-hosting-hostinger-vps.md) (hosting) i
[ADR 0002](../docs/adr/0002-bezpieczenstwo-postgres-i-sekretow.md) (baza i sekrety),
[ADR 0030](../docs/adr/0030-kopie-zapasowe.md) (kopie zapasowe).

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

4. Przywróć DNS, `deploy.sh site` i `caddy`, utwórz `backup.env` i uruchom `deploy.sh backup`. Skasuj rozpakowane pliki
   na swoim komputerze.

Wraca stan z 4:00: późniejsze mecze przepadają, a konta usunięte później wracają. Jeśli stara baza jest jeszcze
czytelna, sprawdź, których kont już w niej nie ma, i usuń je ponownie.

## Czego brakuje przed prawdziwymi graczami

- Uruchomienie kopii na VPS i pierwszy test odtworzenia (kroki wyżej).
- Szyfrowanie dysku (ADR 0002) i monitoring (ADR 0001).
