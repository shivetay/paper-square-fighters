# ADR 0031: Automatyczny powrót do meczu, 10 s od ostatniej odpowiedzi gracza

- **Status:** przyjęty
- **Data:** 2026-12-27
- **Issue:** #19

## Kontekst

Na telefonie krótka utrata zasięgu, zmiana Wi-Fi na sieć komórkową albo telefon odebrany w trakcie meczu to codzienność.
Serwer czekał na gracza 5 s, ale aplikacja sama nie wracała, a po powrocie nie dostałaby planszy: serwer wysyła same różnice.

Dwa fakty z Nakamy 3.43 zmieniają sposób liczenia:

- Przy nagłym braku zasięgu Nakama zamyka stare gniazdo dopiero po ok. 25 s (`socket.pong_wait_ms`). Do tego czasu
  mecz nie dostaje `matchLeave`, więc 5 s liczone od rozłączenia w praktyce nie działało, a rywal grał z nieobecnym.
- `matchLeave` podaje powód: 3 to celowe wyjście, 4 to zerwane połączenie. W module JS jest to obiekt
  opakowujący liczbę, więc trzeba go zamienić na liczbę przed porównaniem.

## Decyzja

**Serwer**

- Gracz ma **10 s** na powrót. Po dłuższej ciszy przegrywa walkowerem.
- Ciszę liczy serwer od ostatniej wiadomości z bieżącej sesji gracza. Aplikacja odpowiada na `PING` co sekundę, więc
  gracz, który gra, nigdy nie milczy. Liczenie zaczyna się od startu odliczania: cisza z poczekalni turnieju albo
  karty gotowości się nie liczy.
- Mecz trwa dalej: Momenty nieobecnego to PUDŁO, a w Szale nie przybywa mu kratek.
- **Celowe wyjście** od startu odliczania to walkower od razu, także gdy rywal milczy.
- Gdy milczą obaj, przegrywa ten, kto zamilkł wcześniej. Gdy zamilkli w odstępie **poniżej 1 s**, jest **remis**:
  `PONG` przychodzi raz na sekundę, więc przy wspólnej awarii sieci taki odstęp nic nie mówi. Serwer czeka wtedy
  z decyzją, aż drugi też przekroczy 10 s. Gdy drugi się odezwie, pierwszy przegrywa walkowerem, a gdy wróci
  pierwszy, mecz trwa.
- Wiadomości i `matchLeave` ze starej sesji się nie liczą, gdy gracz wrócił już nową.
- Wracający, i tylko on, dostaje pełny stan meczu (`SNAPSHOT`, opcode 13). Nie ma w nim ziarna, przyszłych Momentów ani
  tapu rywala.
- Rywal dostaje `RIVAL {away}` (opcode 14) po 3 s ciszy albo od razu po zerwaniu połączenia, a potem po powrocie gracza.

**Aplikacja**

- Po 2,5 s bez `PING` pokazuje „Reconnecting…”, wyłącza TAP i co chwilę próbuje wejść do meczu nowym połączeniem.
  Zaległe tapy przepadają.
- Po minięciu 10 s jest jeszcze jedna próba, bo aplikacja mogła przez ten czas być w tle.
- Rywal widzi „Opponent lost connection”, dopóki gracz nie wróci.
- Nieudany powrót: kartka „Connection lost. The match ended without you.”, potem menu albo drabinka turnieju. Kartka nie
  podaje wyniku, bo aplikacja go nie zna.

**Zakres**

- Wszystkie tryby online: Moment, Szał i Combo, także z botem na serwerze, w grupie i w turnieju.
- Bez zmian: przerwa na karcie gotowości unieważnia mecz ([ADR 0006](0006-potwierdzenie-gotowosci-przed-meczem.md)),
  a z poczekalni turnieju można wyjść i wrócić ([ADR 0015](0015-turniej-w-grupie.md)).

## Rozważane opcje

- **10 s od ciszy gracza** (wybrana): działa tak samo przy każdym rodzaju przerwy i starcza na zmianę sieci.
- **5 s jak dotąd** (odrzucona): nowe połączenie szyfrowane po zmianie sieci często trwa kilka sekund.
- **Liczenie od `matchLeave`** (odrzucona): przy braku zasięgu przychodzi po ok. 25 s.
- **Pauza meczu na czas przerwy** (odrzucona): każdy mógłby zatrzymać mecz przed trudnym Momentem.
- **Wynik na kartce po nieudanym powrocie** (odrzucona): wymagałby osobnego RPC z historią meczów.

## Konsekwencje

- Rywal czeka na walkower do 10 s, ale widzi, dlaczego przeciwnik nie odpowiada, i w tym czasie zdobywa kratki.
- Rozłączenie nadal nie jest furtką: niczego nie cofa, a drugi tap na ten sam Moment po powrocie się nie liczy.
- Starsza wersja aplikacji działa z nowym serwerem: pomija nieznane opcody i odpowiada na `PING`. Sama nie wraca.
- Powrót wymaga nowego logowania konta urządzenia, bo token sesji żyje 60 s.
- Poza zakresem: powrót po ponownym uruchomieniu aplikacji.

## Dotknięte dokumenty

- `docs/02-architektura.md`: opcody 13 i 14, sekcja „Rozłączenie”.
- `.claude/skills/pvp-anti-cheat/SKILL.md`: zasada o rozłączeniu.
- `README.md`: status.
