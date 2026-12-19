# 01. Koncepcja i zasady gry

## Jednym zdaniem

Pojedynek 1v1 na kartce w kratkę: tapujesz jeden przycisk, twoje kratki rosną w stronę przeciwnika, a kto pierwszy zaleje bazę rywala, wygrywa.

## Filary

1. **Jeden przycisk.** Cała gra to tapowanie. Zero menu w trakcie walki, zero decyzji poza tempem.
2. **Krótko.** 30–45 sekund na mecz. Od otwarcia aplikacji do pierwszego tapu poniżej 10 sekund.
3. **Uczciwie.** Brak ulepszeń, brak power-upów, brak przewagi za pieniądze. Wynik zależy tylko od palca.
4. **Rywalizacja.** Globalny ranking i wyzwania znajomych dają powód, żeby wrócić.
5. **Estetyka zeszytu.** Kratka, długopis, ołówek, bazgroły na marginesie.

## Plansza

- Siatka **9 × 15** kratek (pionowo, pod telefon). Rozmiar do strojenia w prototypie.
- Gracz A ma bazę na środku dolnego rzędu: kolumna 4, rząd 14.
- Gracz B ma bazę na środku górnego rzędu: kolumna 4, rząd 0.
- Każdy widzi planszę ze swojej perspektywy: swoja baza zawsze na dole.
- Przycisk TAP w prawym dolnym rogu (dla leworęcznych lustrzanie, opcja w ustawieniach).

## Przebieg meczu

| Faza | Czas | Co się dzieje |
|---|---|---|
| Lobby | 0–5 s | Przeciwnicy widzą nazwy, awatary i ranking |
| Odliczanie | 3 s | 3, 2, 1, TAP! Tapy przed „TAP!” są ignorowane (falstart nie karze, po prostu nie liczy) |
| Walka | 30 s | Normalne zasady |
| Dogrywka | do 15 s | Tylko gdy brak nokautu. Każdy tap zamalowuje 2 kratki |
| Koniec | | Nokaut albo więcej kratek. Remis przy równej liczbie |

Mecz trwa więc 30–45 sekund walki.

## Zasada tapu

Jeden tap zamalowuje jedną kratkę. Gracz nie wybiera, którą. Wybiera ją serwer według stałej reguły, dzięki czemu gra jest deterministyczna i odporna na oszustwa.

**Granica** to kratki sąsiadujące (4-sąsiedztwo: góra, dół, lewo, prawo) z terenem gracza, które do niego nie należą.

Kolejność wyboru kratki z granicy:

1. **Kratka przeciwnika** ma pierwszeństwo przed pustą, jeśli jest na granicy. Tak toczy się walka na linii frontu.
2. Spośród kandydatów wybierz tę **najbliżej bazy przeciwnika** (odległość Manhattan).
3. Remis rozstrzyga **odległość od środkowej kolumny** (preferuj środek, potem szerzej).
4. Dalszy remis rozstrzyga stała kolejność: najpierw lewa, potem prawa strona (z perspektywy gracza), żeby obaj gracze mieli symetryczne zasady.

Efekt: teren rośnie „klinem” w stronę rywala, a gdy kliny się spotkają, zaczyna się przeciąganie liny na froncie.

### Kratka przejęta

Kratka zabrana przeciwnikowi zmienia kolor od razu. Jeśli przez to fragment terenu przeciwnika traci połączenie z jego bazą, **odcięte kratki stają się puste** (nie przechodzą na ciebie). Daje to fajne momenty, gdy jeden tap rozcina linię rywala.

### Baza

- Baza nie może zostać zamalowana zwykłym tapem.
- **Nokaut:** baza leży przy krawędzi, więc ma 3 sąsiadów (lewo, prawo, w głąb planszy). Gdy wszystkie 3 należą do przeciwnika, baza pada i mecz kończy się natychmiast.

## Warunki zwycięstwa

1. Nokaut (otoczenie bazy) w dowolnym momencie.
2. Po walce i dogrywce: więcej kratek.
3. Równa liczba kratek: remis (ranking zmienia się minimalnie).

## Limit tempa

Człowiek tapuje zwykle 6–10 razy na sekundę, rekordziści do ok. 14–16. Serwer przyjmuje maksymalnie **15 tapów na sekundę** na gracza (okno przesuwne). Nadmiar jest odrzucany po cichu. Chroni to przed autoklikerami, nie karząc szybkich ludzi.

## Odczucia (game feel)

- Każdy tap: krótka wibracja (haptics light), dźwięk skrobnięcia długopisu, mikroanimacja kratki „zamalowywanej” kreskami.
- Front: kratki na styku drżą.
- Ostatnie 5 sekund: tykanie zegara, czerwony margines.
- Nokaut: kartka „gnie się”, stempel „KO!” w kolorze zwycięzcy.
- Ekran końca: wynik, zmiana rankingu, przyciski „Rewanż” i „Wyzwij znajomego”.

## Tryby

| Tryb | Opis | Ranking |
|---|---|---|
| Szybki mecz | Matchmaking z graczem o podobnym rankingu | Tak |
| Wyzwanie | Prywatny mecz przez link lub z listy znajomych | Nie (osobny bilans z każdym znajomym) |
| Trening | Bot o regulowanym tempie, offline | Nie |

Gdy w kolejce nikogo nie ma przez 10 s, gracz dostaje bota o tempie dopasowanym do jego rankingu, wyraźnie oznaczonego jako bot. Mecze z botem nie wpływają na ranking.

## Czego świadomie nie robimy

- Ulepszeń, statystyk postaci, power-upów, mnożników za pieniądze.
- Energii czy limitu meczów.
- Trybów, które wymagają czytania instrukcji.

## Ryzyko projektowe

Samo tapowanie szybko się nudzi. Odpowiedzi w projekcie: krótkie mecze, wyraźny ranking z ligami (Ołówek, Długopis, Flamaster, Marker, Złote Pióro), sezony co 4–6 tygodni, bilans z każdym znajomym i kosmetyki do pokazywania się. Pierwszy test prototypu ma zweryfikować, czy 10 meczów pod rząd nadal bawi.
