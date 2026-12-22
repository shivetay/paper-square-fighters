# Serwery na VPS

Decyzje: [ADR 0001](../docs/adr/0001-hosting-hostinger-vps.md) (hosting) i
[ADR 0002](../docs/adr/0002-bezpieczenstwo-postgres-i-sekretow.md) (baza i sekrety).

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

## Czego brakuje przed prawdziwymi graczami

- Szyfrowane kopie bazy poza VPS i test odtworzenia (ADR 0002).
- Szyfrowanie dysku (ADR 0002) i monitoring (ADR 0001).
