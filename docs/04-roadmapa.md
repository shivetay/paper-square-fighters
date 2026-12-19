# 04. Roadmapa

## Etap 0. Dokumentacja i szkielet ✅

- Dokumentacja projektowa, architektura, monetyzacja.
- Szkielet repo: klient Flutter, moduł Nakamy, docker-compose.

## Etap 1. Prototyp: czy to bawi? (1–2 tygodnie)

- Logika planszy w Dart i TS + wspólne przypadki testowe.
- Tryb lokalny: dwóch graczy na jednym telefonie (góra/dół) i gracz vs bot.
- Haptics, dźwięk, animacja zamalowywania.
- **Test:** 5–10 osób gra po 10 meczów. Pytanie: chcesz jeszcze? Strojenie rozmiaru planszy, czasu, limitu tapów.

## Etap 2. Online (2–3 tygodnie)

- Nakama na VPS, mecz autorytatywny, matchmaking, bot przy braku przeciwnika.
- Konto urządzenia, nick.
- Glicko-2 i ranking globalny.
- Rewanż.

## Etap 3. Znajomi (1–2 tygodnie)

- Lista znajomych, kod znajomego.
- Wyzwanie przez link (deep links), push.
- Bilans z każdym znajomym.

## Etap 4. Beta zamknięta (2–4 tygodnie)

- TestFlight + Google Play test zamknięty.
- Analityka, Crashlytics.
- Mierzymy D1/D7, długość sesji, liczbę meczów na sesję.

## Etap 5. Wydanie miękkie

- 1–2 kraje (np. Polska + jeden mały rynek anglojęzyczny).
- Pierwsze kosmetyki: edytor kolorów, narzędzia, reklama nagradzana.
- Ligi, sezon 1.

## Etap 6. Wydanie globalne

- Sklep kosmetyków, „Bez reklam”, interstitiale z limitami.
- Rankingi krajowe.
- Mediacja reklam, karnet sezonowy.

## Otwarte pytania

- Ostateczna nazwa i domena pod linki wyzwań.
- Rozmiar planszy (9×15 czy większa) i czas walki — rozstrzygnie prototyp.
- Czy dodać tryb 2v2 w przyszłości (wymaga przemyślenia zasad).
