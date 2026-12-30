# 04. Roadmapa

## Etap 0. Dokumentacja i szkielet ✅

- Dokumentacja projektowa, architektura, monetyzacja.
- Szkielet repo: klient Flutter, moduł Nakamy, docker-compose.

## Etap 1. Prototyp: czy to bawi? (1–2 tygodnie)

- Tryb Moment: wzrost automatyczny, zaciskający się okrąg, ocena tapu, rozstrzyganie Momentu.
- Logika planszy i Momentu w Dart i TS + wspólne przypadki testowe.
- Trening offline: gracz vs bot o regulowanej precyzji.
- Haptics, dźwięk, animacja zamalowywania i oceny. Dźwięk i wibracje są (syntetyczne efekty z `tools/sounds.py`, przełączniki w ustawieniach); docelowe dźwięki do podmiany.
- **W toku: tryb Szał** (ciągłe tapowanie, ranking punktowy od etapu 2, [ADR 0009](adr/0009-tryb-szal-ciagle-tapowanie.md), [ADR 0011](adr/0011-ranking-punktowy-roczny.md), wypełnianie kartki i szpica: [ADR 0020](adr/0020-szal-wypelnianie-i-szpica.md)): zasady i testy na serwerze, port Dart, prototyp, przełącznik „Moment / Szał” i ekran z licznikiem tapów/s w kliencie. Dźwięk Szału: krótki tik przy każdym tapie. Testy z graczami obejmują też Szał.
- **Tryb Combo** ([ADR 0019](adr/0019-tryb-combo.md)): seria PERFECT z mnożnikiem, plansza A3 (19×26) tylko w tym trybie, tablica `combo_points`. Serwer, port Dart, prototyp i ekrany są gotowe; serwer wdrażamy przed aplikacją. Zostały testy z graczami i sprawdzenie na telefonie.
- Raporty awarii w Crashlytics, za zgodą gracza, przed testami z graczami: gotowe w kliencie, do sprawdzenia w wersji ze sklepu (#27, [ADR 0027](adr/0027-raporty-awarii-i-statystyki.md)).
- **Test:** 5–10 osób gra po 10 meczów. Pytanie: chcesz jeszcze? Strojenie: tempo wzrostu, częstotliwość Momentów, progi ocen, siła, prędkość okręgu, tempo bota i dogrywka w Szale, mnożniki i limit serii w Combo.

## Etap 2. Online (2–3 tygodnie)

- Nakama na VPS, mecz autorytatywny, synchronizacja zegara pod Momenty, matchmaking, bot przy braku przeciwnika.
- Trwałe konto urządzenia, nick, awatar, usuwanie konta ([ADR 0012](adr/0012-nick-awatar-i-usuwanie-konta.md)).
- Opcjonalne powiązanie konta z Google na Androidzie (#26, [ADR 0013](adr/0013-powiazanie-konta-z-google.md)): gotowe w debug APK i w wersji ze sklepu, na razie tylko dla użytkowników testowych Google. iOS później.
- Ranking punktowy: tablice Moment i Szał, zerowane raz w roku, bez lig i sezonów ([ADR 0011](adr/0011-ranking-punktowy-roczny.md)).
- Hall of Fame: numer 1 każdego roku i trybu (#69, [ADR 0024](adr/0024-hall-of-fame.md)).
- Rewanż.

## Etap 3. Grupy i znajomi (1–2 tygodnie)

- Grupy graczy ([ADR 0014](adr/0014-grupy-graczy.md)): zakładanie, wejście kodem i członkowie (#79, zrobione), ranking grupy (#81, zrobione), turniej w grupie (#84, zrobione, [ADR 0015](adr/0015-turniej-w-grupie.md)), wyzwania w grupie (#80).
- Lista znajomych, zaproszenia po nicku i dodawanie do grup (#22, zrobione, [ADR 0026](adr/0026-znajomi.md)).
- Wyzwanie przez link (#23, [ADR 0029](adr/0029-wyzwanie-przez-link.md)): pokój z kodem na 24 godziny, najpierw Android. Serwer, aplikacja i strona zrobione; zostało wdrożenie serwera i sprawdzenie linków w wersji z Google Play.
- Push o wyzwaniu (#24).
- Bilans z każdym znajomym.

## Etap 4. Beta zamknięta (2–4 tygodnie)

- TestFlight + Google Play test zamknięty. Test wewnętrzny Google Play i debug APK działają już wcześniej ([ADR 0005](adr/0005-wydania-android-test-wewnetrzny.md), [WYDANIE](WYDANIE.md)).
- Statystyki z własnego serwera: D1/D7, mecze na gracza, udział trybów, czas szukania rywala (#31, [ADR 0027](adr/0027-raporty-awarii-i-statystyki.md)).
- Test obciążeniowy na docelowym serwerze: boty grające pełne mecze, przed wydaniem miękkim ([ADR 0001](adr/0001-hosting-hostinger-vps.md)).

## Etap 5. Wydanie miękkie

- 1–2 kraje (np. Polska + jeden mały rynek anglojęzyczny).
- Zakup „Bez reklam” (#34, #39, [ADR 0033](adr/0033-zakup-bez-reklam.md)), wcześniej sprawdzony na teście zamkniętym, potem miejsca w grupie ([ADR 0034](adr/0034-dodatkowe-miejsca-w-grupie.md)).
- Pierwsze kosmetyki: pakiety stylistyczne ([ADR 0036](adr/0036-pakiety-stylistyczne.md)), edytor kolorów, reklama nagradzana.
- Ranking punktowy działa już w etapie 2 ([ADR 0011](adr/0011-ranking-punktowy-roczny.md)); pierwsze zerowanie 31.12.2027 ([ADR 0035](adr/0035-ranking-bez-zerowania-2026.md)).
- Energia na szybkie mecze ([ADR 0017](adr/0017-energia.md)): odnawianie i znacznik w menu powstały wcześniej, limit jest wyłączony na serwerach. Zostały reklama za 2 energii, zakup pakietu i włączenie limitu.

## Etap 6. Wydanie globalne

- Sklep kosmetyków. Zakładka Shop powstaje wcześniej, bez płatności ([ADR 0022](adr/0022-sklep-z-kosmetykami.md), [ADR 0023](adr/0023-plansze-i-style-rysowania.md)). Motywy gry (Notebook, Chalkboard, Wood, Brick wall) w zakładce Themes ([ADR 0025](adr/0025-motywy-gry.md)), sprzedawane w pakietach od pierwszego wydania ([ADR 0036](adr/0036-pakiety-stylistyczne.md)). Awatary i emotki do motywów to następna zmiana.
- Rankingi krajowe.
- Przed wydaniem: sprawdzenie nazwy „Paper Square Fighters” w bazach EUIPO i UPRP ([ADR 0029](adr/0029-wyzwanie-przez-link.md)).
- Mediacja reklam, karnet sezonowy.
- Cztery miejsca na reklamy bez nagród powstały wcześniej i działają na Androidzie, iOS czeka ([ADR 0016](adr/0016-reklamy-w-czterech-miejscach.md)).

## Otwarte pytania

- Tempo wzrostu i rytm Momentów na planszy A4 (13×18) — rozstrzygnie prototyp.
- Czy Momenty mają mieć zmyłki (okrąg zwalnia) już w wersji 1.
- Czy dodać tryb 2v2 w przyszłości (wymaga przemyślenia zasad).
- Balans Combo (x8, tempo 0,3 s na A3): rozstrzygną testy z graczami. Symulacja jest przybliżona ([ADR 0019](adr/0019-tryb-combo.md)).
