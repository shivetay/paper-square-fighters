# 03. Monetyzacja

## Zasada nadrzędna

**Za pieniądze kupujesz wygląd, nigdy przewagę w pojedynku.** Gra obiecuje uczciwy pojedynek wyczucia. Każdy zakup wpływający na wynik zabija ranking, a ranking to główny powód, żeby grać.

Jeden wyjątek z górną granicą: energia ([ADR 0017](adr/0017-energia.md)). Dokupiona daje więcej meczów rankingowych, więc pośrednio pomaga w rankingu. Dlatego ma dzienny limit: 5 reklam i 1 pakiet.

## Rekomendowany model: hybryda kosmetyki + reklamy nagradzane

| Źródło | Rola | Priorytet |
|---|---|---|
| Kosmetyki (IAP) | Główne źródło przychodu od zaangażowanych graczy | 1 |
| Reklamy nagradzane (opt-in) | Przychód od większości, która nic nie kupi | 1 |
| Energia (reklama nagradzana albo IAP) | Więcej szybkich meczów po zużyciu 25; [ADR 0017](adr/0017-energia.md) | 2 |
| „Bez reklam” (IAP) | Pierwszy zakup w grze, dla osób, które nie lubią reklam; [ADR 0033](adr/0033-zakup-bez-reklam.md) | 1 |
| Miejsca w grupie (IAP albo reklama nagradzana) | Większa grupa na stałe albo na 24 godziny; [ADR 0034](adr/0034-dodatkowe-miejsca-w-grupie.md) | 2 |
| Karnet sezonowy | Dopiero przy stabilnej bazie graczy. Zależy od sezonów, których ranking nie ma ([ADR 0011](adr/0011-ranking-punktowy-roczny.md)); wymaga nowej decyzji | Później |
| Banery | Tylko menu, profil, szukanie rywala i kartka wyniku ([ADR 0016](adr/0016-reklamy-w-czterech-miejscach.md)); w meczu **nie** | 3 |

### Dlaczego nie banery w meczu

1. Ekran walki to cała kartka plus przycisk w rogu. Baner zabiera miejsce.
2. Przy tapowaniu w okolicy przycisku (a w trybie Szał przy szybkim tapowaniu) będą przypadkowe kliknięcia w reklamę. Google AdMob traktuje to jako nieprawidłowy ruch i może zablokować konto wydawcy.
3. Banery w grach mają najniższe stawki (eCPM) ze wszystkich formatów.

W menu, profilu, przy szukaniu rywala i na kartce wyniku nie tapuje się na czas, więc tam baner jest dozwolony, z odstępem od przycisków. Na kartce wyniku pojawia się z opóźnieniem 1,5 s, bo gracz Szału może jeszcze stukać w TAP ([ADR 0016](adr/0016-reklamy-w-czterech-miejscach.md)).

## Kosmetyki: co sprzedawać

To jest naturalne miejsce na pomysł „płatnego edytora kolorów”. Proponuję go rozbudować do **Piórnika**: wszystko, czym gracz „maluje” swoje kratki i jak się prezentuje.

| Kategoria | Przykłady | Darmowe | Płatne |
|---|---|---|---|
| **Kolor** | Niebieski długopis, czerwony, zielony, czarny | 4 podstawowe | Edytor kolorów (dowolny odcień), gradienty, neon |
| **Okrąg Momentu** | Ołówek, kredka, tusz, iskry | Ołówek | Pozostałe (zawsze tak samo czytelne) |
| **Styl rysowania** ([ADR 0023](adr/0023-plansze-i-style-rysowania.md)) | Narzędzia: długopis, plama farby, zakreślacz, kredka; kształty: kropki, krzyżyki, spirala. Widzi go też rywal | Długopis (kreskowanie) | Pozostałe |
| **Stempel KO** | „KO!”, czaszka, buźka, piorun, własny podpis | „KO!” | Pozostałe |
| **Awatar** ([ADR 0022](adr/0022-sklep-z-kosmetykami.md)) | Bazgroły: ludzik, kot, rakieta, potwór | 4 | 14 na start |
| **Emotki** ([ADR 0022](adr/0022-sklep-z-kosmetykami.md)) | Reakcje w meczu w 6 kategoriach: powitanie, smutek, wyzwanie, śmieszna, pożegnanie, uznanie | 7 | 6 na start |
| **Kartka** ([ADR 0022](adr/0022-sklep-z-kosmetykami.md), [ADR 0023](adr/0023-plansze-i-style-rysowania.md)) | Kratka, linia, papier milimetrowy, karton, 4 jednokolorowe, 2 brystole; widzi ją tylko właściciel; tylko w motywie Notebook | Kratka | Pozostałe |
| **Motyw gry** ([ADR 0025](adr/0025-motywy-gry.md)) | Materiał całej gry: Notebook (zeszyt), Chalkboard (tablica), Wood (deski), Brick wall (cegła); widzi go tylko właściciel. Zestaw z motywem: 6 awatarów i 6 emotek w jego stylu | Notebook | Pozostałe |

Uwagi projektowe:

- **Edytor kolorów** jako jednorazowy zakup (odblokowanie na zawsze) zamiast płacenia za każdy kolor. Prosty, uczciwy, dobrze się sprzedaje jako pierwszy zakup.
- Kolor przeciwnika: gracz zawsze widzi czytelny kontrast. Jeśli obaj wybiorą podobny kolor, klient pokazuje przeciwnikowi jego kolor alternatywny. Kosmetyka nie może obniżać czytelności.
- Kosmetyki zdobywalne też za grę (wyzwania dzienne, wynik w rocznym rankingu punktowym), żeby darmowi gracze mieli się czym chwalić.
- Zakup przechodzi przez Google Play lub App Store. Nakama waliduje paragon i zapisuje kosmetyk po stronie serwera; klient niczego sam sobie nie przyznaje ([ADR 0004](adr/0004-platnosci-sklepy-i-reklamy-ssv.md)).

### Proponowane ceny (Polska / USA)

| Produkt | PLN | USD |
|---|---|---|
| Energia: 25 sztuk, najwyżej 1 pakiet dziennie | 4,99 zł | do ustalenia |
| Edytor kolorów (na zawsze) | 9,99 zł | 2,99 |
| 6 emotek ([ADR 0036](adr/0036-pakiety-stylistyczne.md)) | 2,99 zł | do ustalenia |
| 14 awatarów | 6,99 zł | do ustalenia |
| 9 kartek | 7,99 zł | do ustalenia |
| Motyw gry (Chalkboard, Wood albo Brick wall) | 9,99 zł | do ustalenia |
| 6 stylów rysowania | 14,99 zł | do ustalenia |
| 3 motywy razem | 19,99 zł | do ustalenia |
| Bez reklam (usuwa banery; nagradzane zostają jako opcja) | 14,99 zł | 3,99 |
| 6 miejsc w grupie na stałe, bez limitu zakupów | 4,99 zł | do ustalenia |
| Pakiet startowy, oferta raz (skład do ustalenia: styli rysowania nie sprzedajemy pojedynczo) | 19,99 zł | 4,99 |
| Karnet sezonowy (etap późniejszy) | 19,99 zł | 4,99 |

Apple i Google pobierają 15% przy przychodzie do 1 mln USD rocznie (program dla małych firm, trzeba się zapisać).

Rozważyć walutę miękką „Kredki” (zdobywana grając i z reklam nagradzanych, kupowana za pieniądze) do zakupu pojedynczych kosmetyków w rotującym sklepie. Na start można bez niej: prościej i czytelniej.

## Reklamy: jakie, gdzie, jak często

### Nagradzane (rewarded) — tak, to podstawa

Gracz sam decyduje, że ogląda. Najwyższe stawki, najmniej szkodzą retencji.

Miejsca:

1. **Skrzynka dnia:** obejrzyj reklamę, odbierz losowy kosmetyk lub Kredki. Raz dziennie lub do 3 razy dziennie.
2. **Przymierz przed zakupem:** obejrzyj reklamę, używaj płatnego narzędzia przez 3 mecze. Dobrze napędza sprzedaż.
3. **Podwójne Kredki po meczu** (jeśli wprowadzimy walutę).
4. **Energia:** 2 za reklamę, do 5 reklam dziennie ([ADR 0017](adr/0017-energia.md)).
5. **Miejsca w grupie:** 2 na 24 godziny za reklamę, bez limitu reklam ([ADR 0034](adr/0034-dodatkowe-miejsca-w-grupie.md)).

Nigdy: reklama za coś, co wpływa na wynik meczu albo wprost na punkty rankingu (np. „ochrona przed spadkiem rankingu”).

Nagrodę przyznaje serwer: Google wywołuje endpoint Nakamy (SSV), a serwer sprawdza podpis przed przyznaniem nagrody. Plik `app-ads.txt` leży na domenie gry ([ADR 0004](adr/0004-platnosci-sklepy-i-reklamy-ssv.md)).

### Baner pod kartką wyniku

- Reklama jest widoczna, ale niczego nie blokuje: stoi pod kartką, a „Menu” i „Next match” działają od razu ([ADR 0016](adr/0016-reklamy-w-czterech-miejscach.md)).
- Reklam pełnoekranowych ani okien z reklamą gra nie pokazuje.
- Baner jest po każdym meczu, bez limitów, bo na nic nie każe czekać i niczego nie trzeba zamykać.
- Wyłączany zakupem „Bez reklam”, jak pozostałe banery.

### Sieci reklamowe

- **Start: Google AdMob.** Najprostsza integracja (`google_mobile_ads` we Flutterze), dobre stawki w Polsce.
- **Po ok. 1 000+ aktywnych graczy dziennie: mediacja AppLovin MAX** (lub AdMob mediation) z kilkoma sieciami (AppLovin, Unity Ads, Meta Audience Network, Mintegral). Licytacja sieci między sobą podnosi przychód.
- RODO/ATT: formularz zgody (Google UMP SDK) w UE przed startem SDK, tylko reklamy niespersonalizowane ([ADR 0018](adr/0018-zgoda-na-reklamy.md)). Okno App Tracking Transparency na iOS do rozstrzygnięcia.
- Gra **nie** jest skierowana do dzieci (13+), żeby uniknąć ograniczeń reklam rodzinnych. Przy oznaczeniu „dla dzieci” zmienia się cały model.

## Realistyczne oczekiwania

- Gry tego typu zarabiają głównie skalą. Przy małej bazie graczy przychód z reklam to zwykle kilka groszy dziennie na aktywnego gracza.
- Kosmetyki kupuje typowo 1–3% graczy, ale dają większość przychodu w grach z rywalizacją.
- Najważniejszy wskaźnik na etapie testów to **retencja D1 i D7**, nie przychód. Monetyzację włączamy dopiero, gdy D1 > 35%. Wyjątki: „Bez reklam” ([ADR 0033](adr/0033-zakup-bez-reklam.md)), miejsca w grupie ([ADR 0034](adr/0034-dodatkowe-miejsca-w-grupie.md)) i pakiety stylistyczne ([ADR 0036](adr/0036-pakiety-stylistyczne.md)).

## Kolejność wdrażania

Cztery miejsca na reklamy bez nagród działają na Androidzie: w release prawdziwe, w debug testowe reklamy Google. Przed nimi gra zbiera zgodę ([ADR 0018](adr/0018-zgoda-na-reklamy.md)), a iOS czeka ([ADR 0016](adr/0016-reklamy-w-czterech-miejscach.md)).

1. Prototyp i beta: mierzymy zabawę i retencję; na teście zamkniętym sprawdzamy zakup „Bez reklam”.
2. Wydanie miękkie (1–2 kraje): „Bez reklam”, miejsca w grupie, pakiety stylistyczne, edytor kolorów, reklama nagradzana „skrzynka dnia”.
3. Pełne wydanie: kolejne pakiety, w tym awatary i emotki do motywów.
4. Po stabilizacji: karnet sezonowy (wymaga decyzji o sezonach, [ADR 0011](adr/0011-ranking-punktowy-roczny.md)), mediacja reklam.

## Źródła

- [Unity: Game monetization models and strategies](https://unity.com/resources/mobile-game-monetization-guide)
- [Sensor Tower: Mobile Game Ad Monetization in 2026](https://gamedevreports.substack.com/p/sensor-tower-mobile-game-ad-monetization)
- [MonetizeMore: 2026 AdMob & Mobile Monetization Playbook](https://www.monetizemore.com/blog/admob-monetization/)
- [Adapty: Top 7 mobile game monetization models in 2026](https://www.adapty.io/blog/mobile-game-monetization)
