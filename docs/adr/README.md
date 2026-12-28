# Decyzje (ADR)

Decyzje trudne do odwrócenia albo zmieniające projekt gry. Plik `NNNN-krotki-tytul.md`, numeracja
od `0001`. Jak pisać: skill `adr` w `.claude/skills/`. Po ADR-ze aktualizujesz dotknięty dokument
w `docs/` (koncepcja, architektura, monetyzacja, roadmapa). Gdy dokument i kod się rozjeżdżają,
ADR mówi, jak ma być, a kod, jak jest teraz.

## Lista

| Nr | Tytuł | Status | Data |
|---|---|---|---|
| 0001 | [Hosting serwera gry na VPS Hostinger](0001-hosting-hostinger-vps.md) | proponowany | 2026-12-20 |
| 0002 | [Bezpieczeństwo PostgreSQL i sekretów na produkcji](0002-bezpieczenstwo-postgres-i-sekretow.md) | proponowany | 2026-12-20 |
| 0003 | [Logowanie: konto urządzenia z powiązaniem Google i Apple](0003-logowanie-konto-urzadzenia-google-apple.md) | przyjęty (iOS odłożony) | 2026-12-20 |
| 0004 | [Płatności: zakupy w sklepach i reklamy AdMob z weryfikacją na serwerze](0004-platnosci-sklepy-i-reklamy-ssv.md) | proponowany | 2026-12-20 |
| 0005 | [Wydania Android przez GitHub Actions na test wewnętrzny Google Play](0005-wydania-android-test-wewnetrzny.md) | proponowany | 2026-12-21 |
| 0006 | [Potwierdzenie gotowości 5 s przed meczem z matchmakera](0006-potwierdzenie-gotowosci-przed-meczem.md) | przyjęty | 2026-12-21 |
| 0007 | [Kratki z wygranego Momentu: połowa do przodu, reszta na boki](0007-kratki-z-momentu-do-przodu-i-na-boki.md) | przyjęty, częściowo zastąpiony przez 0008 | 2026-12-21 |
| 0008 | [Wzrost rzędami od bazy i piramida z kratek z Momentu](0008-wzrost-rzedami-od-bazy.md) | przyjęty | 2026-12-21 |
| 0009 | [Tryb Szał (ciągłe tapowanie)](0009-tryb-szal-ciagle-tapowanie.md) | przyjęty, częściowo zastąpiony przez 0020 | 2026-12-21 |
| 0010 | [Interfejs gry tylko po angielsku](0010-interfejs-tylko-po-angielsku.md) | przyjęty | 2026-12-21 |
| 0011 | [Ranking punktowy zerowany raz w roku](0011-ranking-punktowy-roczny.md) | przyjęty | 2026-12-21 |
| 0012 | [Nick, awatar i usuwanie konta](0012-nick-awatar-i-usuwanie-konta.md) | przyjęty | 2026-12-21 |
| 0013 | [Powiązanie konta z Google](0013-powiazanie-konta-z-google.md) | przyjęty | 2026-12-22 |
| 0014 | [Grupy graczy z własnym rankingiem](0014-grupy-graczy.md) | przyjęty, uzupełniony przez 0026 | 2026-12-22 |
| 0015 | [Turniej pucharowy w grupie](0015-turniej-w-grupie.md) | przyjęty | 2026-12-22 |
| 0016 | [Reklamy w czterech stałych miejscach, bez nagród](0016-reklamy-w-czterech-miejscach.md) | przyjęty | 2026-12-22 |
| 0017 | [Energia na szybkie mecze z człowiekiem](0017-energia.md) | przyjęty | 2026-12-22 |
| 0018 | [Zgoda na reklamy przed startem SDK, tylko niespersonalizowane](0018-zgoda-na-reklamy.md) | przyjęty | 2026-12-22 |
| 0019 | [Tryb Combo: serie PERFECT z mnożnikiem, plansza A3 tylko w tym trybie](0019-tryb-combo.md) | przyjęty | 2026-12-22 |
| 0020 | [Szał wypełnia kartkę, potem przepycha szpicę](0020-szal-wypelnianie-i-szpica.md) | przyjęty | 2026-12-22 |
| 0021 | [Wymuszona aktualizacja z Google Play](0021-wymuszona-aktualizacja.md) | przyjęty | 2026-12-23 |
| 0022 | [Sklep z kosmetykami: awatary, emotki i kartki](0022-sklep-z-kosmetykami.md) | przyjęty | 2026-12-23 |
| 0023 | [Nowe plansze i płatne style rysowania kratek](0023-plansze-i-style-rysowania.md) | przyjęty | 2026-12-23 |
| 0024 | [Hall of Fame, numer 1 każdego roku](0024-hall-of-fame.md) | przyjęty | 2026-12-23 |
| 0025 | [Motywy całej gry](0025-motywy-gry.md) | przyjęty | 2026-12-23 |
| 0026 | [Znajomi i dodawanie ich do grup](0026-znajomi.md) | przyjęty | 2026-12-23 |
| 0027 | [Raporty awarii w Crashlytics, statystyki z własnego serwera](0027-raporty-awarii-i-statystyki.md) | przyjęty | 2026-12-24 |
| 0028 | [Samouczek: dwa pierwsze mecze z botem i karteczki](0028-samouczek-dwa-mecze-z-botem.md) | przyjęty | 2026-12-24 |
| 0029 | [Wyzwanie przez link: pokój z kodem na 24 godziny](0029-wyzwanie-przez-link.md) | przyjęty | 2026-12-25 |
| 0030 | [Kopie zapasowe w Cloudflare R2, szyfrowane kluczem właściciela](0030-kopie-zapasowe.md) | przyjęty | 2026-12-27 |
| 0031 | [Automatyczny powrót do meczu, 10 s od ostatniej odpowiedzi gracza](0031-powrot-do-meczu.md) | przyjęty | 2026-12-27 |
| 0032 | [Alarmy o awarii serwera przez healthchecks.io](0032-alarmy-serwera.md) | przyjęty | 2026-12-28 |
| 0033 | [Zakup „Bez reklam” jako pierwszy zakup w grze](0033-zakup-bez-reklam.md) | przyjęty | 2026-12-28 |
| 0034 | [Dodatkowe miejsca w grupie za reklamę albo na stałe za pieniądze](0034-dodatkowe-miejsca-w-grupie.md) | przyjęty | 2026-12-28 |
| 0035 | [Ranking nie zeruje się na koniec 2026](0035-ranking-bez-zerowania-2026.md) | przyjęty | 2026-12-28 |
| 0036 | [Pakiety stylistyczne i ich ceny](0036-pakiety-stylistyczne.md) | przyjęty | 2026-12-28 |
