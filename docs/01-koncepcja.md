# 01. Koncepcja i zasady gry

## Jednym zdaniem

Pojedynek 1v1 na kartce w kratkę: twoje kratki same rosną w stronę przeciwnika, a ty w kluczowych momentach oddajesz **jeden precyzyjny tap**. Kto trafi lepiej, ten wypycha front i w końcu zalewa bazę rywala.

## Tryby gry

| Tryb | Opis | Kiedy |
|---|---|---|
| **Moment** (tryb główny) | Pojedyncze tapy w kluczowych momentach. Liczy się wyczucie czasu, nie szybkość palca | Wersja 1 |
| **Szał** (tryb alternatywny) | Ciągłe tapowanie: gracze wypełniają kartkę, potem przepychają szpicę na środku. Wygrywa szybszy palec | Etap 1 (w toku), ranking punktowy od etapu 2 ([ADR 0009](adr/0009-tryb-szal-ciagle-tapowanie.md), [ADR 0020](adr/0020-szal-wypelnianie-i-szpica.md)) |
| **Combo** (tryb trzeci) | Moment z serią PERFECT: kolejne PERFECT-y mnożą siłę, plansza A3 | Etap 1, z rankingiem punktowym ([ADR 0019](adr/0019-tryb-combo.md)) |

Dalej opisany jest tryb Moment. Zasady Szału są w sekcji [Tryb Szał](#tryb-szał), a Combo w sekcji [Tryb Combo](#tryb-combo).

## Filary

1. **Jeden przycisk, jeden tap.** Gracz nie spamuje. Każdy tap ma znaczenie i gracz widzi jego skutek. Dotyczy trybu Moment. Szał to świadomy wyjątek w osobnym trybie ([ADR 0009](adr/0009-tryb-szal-ciagle-tapowanie.md)).
2. **Krótko.** 30–40 sekund na mecz. Od otwarcia aplikacji do pierwszego tapu poniżej 10 sekund.
3. **Uczciwie.** Brak ulepszeń, brak power-upów, brak przewagi w meczu za pieniądze. Wynik zależy tylko od wyczucia. Dokupiona energia daje więcej meczów rankingowych, z dziennym limitem ([ADR 0017](adr/0017-energia.md)).
4. **Rywalizacja.** Globalny ranking i wyzwania znajomych dają powód, żeby wrócić.
5. **Estetyka zeszytu.** Kratka, długopis, ołówek, bazgroły na marginesie.

## Plansza

- Siatka **13 × 18** kratek: blisko proporcji kartki A4, pionowo, pod telefon. Szerokość nieparzysta, żeby bazy stały na środku.
- W trybie Combo plansza to **A3: 19 × 26** kratek ([ADR 0019](adr/0019-tryb-combo.md)). Moment i Szał zostają na 13 × 18.
- Gracz A ma bazę na środku dolnego rzędu, gracz B na środku górnego.
- Każdy widzi planszę ze swojej perspektywy: swoja baza zawsze na dole.
- Przycisk TAP w prawym dolnym rogu (dla leworęcznych lustrzanie, opcja w ustawieniach).

## Przebieg meczu

| Faza | Czas | Co się dzieje |
|---|---|---|
| Lobby | 0–5 s | Przeciwnicy widzą nazwy, awatary i ranking |
| Gotowość | do 5 s | Tylko szybki mecz z człowiekiem: obaj klikają „Gotowy!”, inaczej mecz przepada bez wyniku ([ADR 0006](adr/0006-potwierdzenie-gotowosci-przed-meczem.md)) |
| Odliczanie | 3 s | 3, 2, 1, START! |
| Walka | 30 s | Teren rośnie sam, co kilka sekund przychodzi Moment |
| Finał | 1 Moment | Tylko przy remisie w kratkach: jeden Moment, kto wygra, wygrywa mecz |
| Koniec | | Nokaut albo więcej kratek |

W trybie Szał przebieg jest inny: bez Momentów i wzrostu, z dogrywką 15 s tylko przy remisie ([Tryb Szał](#tryb-szał)).

## Wzrost automatyczny

- Teren obu graczy rośnie sam, **1 kratka co 0,6 s**, w tym samym rytmie dla obu. W trybie Combo: **co 0,3 s** ([ADR 0019](adr/0019-tryb-combo.md)).
- Kratka wybierana jest według [reguły wyboru kratki](#reguła-wyboru-kratki).
- Teren rośnie rzędami od bazy, od środka na boki. Przy obecnym tempie w meczu wypełniają się około 3 rzędy z każdej strony, resztę kartki zdobywają Momenty.
- Gdy fronty się spotkają, stają. Ruszyć je mogą tylko Momenty.

## Moment

Moment to kluczowa chwila, w której gracz oddaje jeden tap.

1. **Zapowiedź.** Co 2,5–4 s po poprzednim Momencie (losowo, ale tak samo dla obu graczy) wokół przycisku TAP pojawia się okrąg narysowany ołówkiem i zaczyna się zaciskać. Trwa to **1,2 s**. Wzrost automatyczny na ten czas się zatrzymuje, plansza lekko przygasa.
2. **Tap.** Gracz ma jeden tap. Celem jest trafić w chwili, gdy okrąg dotknie obwódki przycisku.
3. **Ocena** według odchylenia od idealnej chwili (w grze nazwy ocen są po angielsku, np. PERFECT!, zob. [ADR 0010](adr/0010-interfejs-tylko-po-angielsku.md)):

| Ocena | Odchylenie | Siła |
|---|---|---|
| PERFEKT | ≤ 40 ms | 5 kratek |
| DOBRZE | ≤ 100 ms | 3 kratki |
| OK | ≤ 200 ms | 2 kratki |
| PUDŁO | > 200 ms albo brak tapu | 0 |
| FALSTART | tap przed pojawieniem się okręgu lub więcej niż 400 ms za wcześnie | 0, a przeciwnik dostaje +1 kratkę |

4. **Rozstrzygnięcie.** Moment wygrywa gracz z lepszą oceną, a przy tej samej ocenie ten z mniejszym odchyleniem. Siła oceny mówi, jak daleko idzie czubek, a zwycięzca zamalowuje czubek i piramidę pod nim (zob. [kratki z wygranego Momentu](#reguła-wyboru-kratki)). Przy tej samej ocenie siła spada o 1, bo to wyrównany pojedynek. Przegrany nie dostaje nic. Gdy obaj spudłują, nikt nic nie dostaje.
5. **Efekt.** Wygrane kratki zamalowują się jedna po drugiej z animacją i dźwiękiem, żeby było widać, że to „mój tap”. Rysuje je styl wybrany przez gracza, domyślnie kreskowanie długopisem ([ADR 0023](adr/0023-plansze-i-style-rysowania.md)).

Każdy tap poza Momentem jest ignorowany, bez kary. Kara grozi tylko za falstart w trakcie zapowiedzi, żeby nie opłacało się tapać na ślepo.

W 30-sekundowej walce wypada **6–7 Momentów**. Ostatni Moment przed końcem walki to **Moment Finałowy** z podwójną siłą: daje szansę na odwrócenie wyniku. W trybie Combo Moment Finałowy nie ma podwójnej siły ([ADR 0019](adr/0019-tryb-combo.md)).

### Wariacje do sprawdzenia w prototypie

- Okrąg zaciska się z różną prędkością (1,0–1,5 s), żeby nie dało się wyuczyć jednego rytmu.
- „Zmyłka”: okrąg zwalnia w połowie. Wymaga patrzenia, nie liczenia w głowie.
- Siła zależna od różnicy ocen zamiast stałej tabeli.

## Reguła wyboru kratki

Ani wzrost automatyczny, ani wygrany Moment nie pozwalają wybrać kratki. Wybiera ją serwer według stałej reguły, dzięki czemu gra jest deterministyczna i odporna na oszustwa.

**Granica** to kratki sąsiadujące (góra, dół, lewo, prawo) z terenem gracza, które do niego nie należą.

**Wzrost automatyczny** (i tap w Szale przed spotkaniem graczy) zajmuje tylko puste kratki z granicy:

1. **Rzędami od bazy:** najpierw cały rząd bazy, potem rząd wyżej (dla B niżej), więc teren to pas przez całą szerokość kartki ([ADR 0008](adr/0008-wzrost-rzedami-od-bazy.md)).
2. W rzędzie: bliżej środkowej kolumny, czyli od środka na boki.
3. Dalszy remis: najpierw lewa, potem prawa strona (z perspektywy gracza).

Gdy pustych kratek na granicy brak, wzrost stoi. Front przesuwają tylko Momenty, a w Szale [szpica](#tryb-szał).

**Atak** (pierwsza kratka z wygranego Momentu i bonusu, zob. niżej):

1. **Kratka przeciwnika** ma pierwszeństwo przed pustą.
2. Spośród kandydatów ta **najbliżej bazy przeciwnika**.
3. Remis: bliżej środka, potem lewa przed prawą.

**Kratki z wygranego Momentu** (i z bonusu za falstart): czubek idzie do przodu, a pod nim zamalowuje się cała piramida ([ADR 0007](adr/0007-kratki-z-momentu-do-przodu-i-na-boki.md), [ADR 0008](adr/0008-wzrost-rzedami-od-bazy.md)):

1. Czubek: ⌈2n/3⌉ kratek po kolei według reguły ataku powyżej (PERFEKT 4, DOBRZE 2, OK 2, Moment Finałowy podwójnie).
2. Piramida: każda kratka, dla której rząd od własnej bazy + odległość od kolumny czubka jest mniejsza niż rząd czubka. Zbocza idą pod kątem 45° od czubka do krawędzi kartki. Kratki przeciwnika pod zboczami też, z odcinaniem jak zwykle. Kolejność: od podstawy, kratka przeciwnika przed pustą, bliżej środka, lewa przed prawą.

Liczba kratek zależy od tego, ile miejsca jest pod piramidą: wczesny PERFEKT daje kilkanaście kratek, późny kilka. W trybie Szał każdy tap to jedna kratka, bez piramidy ([ADR 0020](adr/0020-szal-wypelnianie-i-szpica.md)).

Symulacja (300 meczów z botem na scenariusz, ze wzrostem rzędami) pokazuje, że przy wyrównanych Momentach mecz zwykle kończy się na punkty (np. 140:62, nokaut w ok. 1 na 10 meczów), a nokaut jest nagrodą za przewagę: gracz dużo precyzyjniejszy od rywala nokautuje w ok. 4 na 5 meczów, średnio po ok. 25 s. Do końca meczu kartka zapełnia się prawie cała.

### Kratka przejęta

Kratka zabrana przeciwnikowi zmienia kolor od razu. Jeśli przez to fragment terenu przeciwnika traci połączenie z jego bazą, **odcięte kratki stają się puste**.

### Baza i nokaut

- Bazy nie da się zamalować.
- Baza leży przy krawędzi, więc ma 3 sąsiadów. Gdy wszystkie 3 należą do przeciwnika, następuje **nokaut** i mecz kończy się natychmiast.

## Warunki zwycięstwa

1. Nokaut w dowolnym momencie.
2. Po 30 s walki: więcej kratek.
3. Równa liczba kratek: Finał, czyli jeden Moment, który rozstrzyga mecz. Jeśli obaj spudłują, jest remis.

## Odczucia (game feel)

- Zapowiedź Momentu: plansza przygasa, okrąg ołówkiem, narastający szelest.
- Tap: wibracja. Po Momencie nad przyciskiem odręczny wynik: kto zyskał ile kratek i oba tapy z odchyleniem (np. „Bot +4 / Ty: PERFEKT! (22 ms). Bot: PERFEKT! (9 ms)”).
- Wygrany Moment: kratki zamalowują się seriami pociągnięć, front drży.
- Ostatnie 5 sekund: tykanie zegara, czerwony margines.
- Nokaut: kartka „gnie się”, stempel „KO!” w kolorze zwycięzcy.
- Ekran końca: wynik, statystyka Momentów (np. 5/7 wygranych, 2× PERFEKT), zmiana punktów rankingu (np. „+3 · 42 pts”, [ADR 0011](adr/0011-ranking-punktowy-roczny.md)), „Rewanż”, „Wyzwij znajomego”.

## Tryby rozgrywki

| Tryb | Opis | Ranking |
|---|---|---|
| Szybki mecz | Matchmaking z pierwszym wolnym rywalem; dwa pierwsze mecze nowego gracza są z botem ([Samouczek](#samouczek)). Przełącznik „Moment / Szał / Combo” w menu | Tak: roczna tablica punktów, osobna dla Momentu, Szału i Combo; numer 1 roku trafia do Hall of Fame ([ADR 0024](adr/0024-hall-of-fame.md)) ([ADR 0011](adr/0011-ranking-punktowy-roczny.md), [ADR 0019](adr/0019-tryb-combo.md)) |
| Wyzwanie | Prywatny mecz przez link do pokoju ważnego 24 godziny ([ADR 0029](adr/0029-wyzwanie-przez-link.md)) lub z listy znajomych | Nie (osobny bilans z każdym znajomym) |
| Trening | Bot o regulowanej precyzji, offline. Przełącznik „Moment / Szał / Combo” w menu | Nie |

Gdy w kolejce nikogo nie ma przez 10 s, gracz dostaje bota o precyzji dopasowanej do jego poziomu (sposób doboru do ustalenia), wyraźnie oznaczonego jako bot. Mecze z botem nie wpływają na ranking.

## Samouczek

Nowy gracz uczy się w meczu, nie z instrukcji ([ADR 0028](adr/0028-samouczek-dwa-mecze-z-botem.md)). Pierwsze dwa mecze z „Quick match” są z łatwym botem w telefonie, bez energii. Krótkie karteczki pokazują się raz: cel trybu przed odliczaniem, okrąg przy pierwszym Momencie (mecz wtedy stoi), wynik pierwszego tapu, nokaut w następnym meczu i podwójny Moment Finałowy. Gracz z punktami w rankingu nie widzi ani rozgrzewki, ani karteczek.

## Tryb Szał

Alternatywny tryb z ciągłym tapowaniem, wygrywa szybszy palec. Zasady: [ADR 0009](adr/0009-tryb-szal-ciagle-tapowanie.md).

- **Walka:** 30 s, bez wzrostu automatycznego i bez Momentów. Start z samą bazą.
- **Wypełnianie:** każdy przyjęty tap zamalowuje jedną pustą kratkę, rzędami od własnej bazy, jak [wzrost automatyczny](#reguła-wyboru-kratki) ([ADR 0020](adr/0020-szal-wypelnianie-i-szpica.md)).
- **Szpica:** gdy na kartce nie ma już pustych kratek (albo rywal odciął gracza od ostatnich), tap przebija się środkową kolumną o jeden rząd i zabiera rywalowi jedną kratkę. Obie szpice idą tą samą kolumną, więc tap rywala cofa Twoją. Pod bazą kolejne 4 tapy otaczają ją, najpierw z lewej, potem z prawej, a tap rywala odbiera ostatnią z tych kratek. Ze środka kartki nokaut to 12 tapów przewagi.
- **Dogrywka:** tylko przy remisie w kratkach po 30 s. Trwa do 15 s, a tap daje 2 kratki. Kończy ją nokaut albo koniec czasu: więcej kratek wygrywa, po równo remis. Bez remisu mecz kończy się po 30 s.
- **Nokaut** w każdej chwili kończy mecz, jak w trybie Moment.
- **Limit:** serwer przyjmuje najwyżej 12 tapów/s na gracza (okno 1 s), nadmiar odrzuca po cichu. Zbyt równe odstępy między tapami dają flagę do przeglądu, bez automatycznego bana.
- **Ranking:** tablica punktów Szału (`frenzy_points`), osobna od Momentu, zerowana raz w roku ([ADR 0011](adr/0011-ranking-punktowy-roczny.md)). Dochodzi w etapie 2.
- **Bot:** stałe tempo zależne od poziomu: łatwy 5 tapów/s, normalny 7, trudny 9, z lekkim losowym rozrzutem. Mecze z botem nie wpływają na ranking.
- **Ekran:** bez okręgu Momentu. Duży przycisk TAP i licznik tapów/s. Przełącznik „Moment / Szał” w menu przy szybkim meczu i treningu.

### Wariacje do sprawdzenia w prototypie (Szał)

- Zmienny koszt tapu (np. każdy kolejny tap w tym samym oknie kosztuje więcej). Odłożone, do sprawdzenia przed wdrożeniem.

## Tryb Combo

Trzeci tryb, oparty na Momencie: te same progi ocen, siły, harmonogram, 30 s walki, Finał przy remisie i falstart +1 jak w [trybie Moment](#moment). Zasady: [ADR 0019](adr/0019-tryb-combo.md).

- **Seria PERFECT:** pierwszy PERFECT w serii mnoży siłę x1, drugi x2, trzeci x4, czwarty i kolejne x8 (limit). Każda inna ocena albo brak tapu zeruje serię.
- **Własna seria:** serię liczy się z własnych PERFECT-ów. Własny PERFECT podtrzymuje serię, nawet gdy rywal trafił dokładniej. Kratki dostaje tylko zwycięzca Momentu.
- **Mnożnik:** działa na siłę zwycięzcy, czyli na to, jak daleko idzie czubek; piramida pod nim jak w Momencie. Przy tej samej ocenie najpierw −1 siły, potem mnożnik. Bonus za falstart bez mnożnika.
- **Moment Finałowy:** bez własnego x2.
- **Plansza:** A3, 19 × 26 kratek. Wzrost co 0,3 s zamiast 0,6 s.
- **Ekran:** przy przycisku TAP mnożnik następnego PERFECT gracza, przy awatarze rywala jego mnożnik. Od drugiego PERFECT w serii nad planszą błyska „COMBO ×2!”, a kartonik z mnożnikiem zostaje na ekranie do końca serii. Im większy mnożnik, tym mocniej się rusza i tym cieplejszy ma kolor: ×2 niebieski, ×4 fioletowy, ×8 pomarańczowy na żółtym.
- **Ranking:** tablica `combo_points` (3/1/0 punktów, osobna od Momentu i Szału). Mecze z botem nie wpływają na ranking.

## Czego świadomie nie robimy

- Ulepszeń, statystyk postaci, power-upów, mnożników za pieniądze.
- Limitu na trening, boty, grupy i turnieje. Energię kosztuje tylko szybki mecz z człowiekiem: 25 na start, jedna wraca co 20 minut ([ADR 0017](adr/0017-energia.md)).
- Trybów, które wymagają czytania instrukcji.

## Ryzyko projektowe

- **Za mało do roboty:** między Momentami gracz tylko patrzy. Odpowiedź: Momenty co 2,5–4 s, krótki mecz, wyraźny efekt każdego tapu. Prototyp sprawdzi, czy rytm nie jest za wolny.
- **Opóźnienie sieci:** ocena tapu liczona jest względem zegara zsynchronizowanego z serwerem (szczegóły w [architekturze](02-architektura.md#moment-w-sieci)), więc ping nie powinien decydować o wyniku.
- **Powtarzalność:** zmienna prędkość okręgu i zmyłki, roczna tablica punktów, bilans ze znajomymi, kosmetyki.
