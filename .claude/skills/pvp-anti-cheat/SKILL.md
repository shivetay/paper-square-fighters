---
name: pvp-anti-cheat
description: >
  Zasady ochrony meczów 1v1 przed oszustwami w Paper Square Fighters: klient nie jest zaufany,
  wysyła tylko tap `{momentId, at}` (w Szale liczbę tapów `{n}`), serwer ocenia, wybiera kratki i rozstrzyga mecz, sprawdza
  wiarygodność czasu tapu względem RTT i flaguje nieludzką precyzję. Użyj przy pracy nad Momentem,
  oceną tapu, synchronizacją zegara, pętlą meczu, opcodami, matchmakingiem, botem, wyzwaniami,
  rankingiem, nagrodami i każdym kodzie, który wysyła dane gry do Nakamy.
---

# Anti-cheat w meczach 1v1

Gracz ma pełną kontrolę nad swoim telefonem: może podmienić aplikację, czytać i wysyłać własne
wiadomości do gniazda Nakamy, odtwarzać je i sterować nimi skryptem. Dlatego wszystko, co decyduje
o wyniku, liczy serwer, a jedyne, co klient wnosi, to czas swojego tapu, i ten czas serwer
sprawdza.

## Zasady

1. **Klient wysyła tylko tap.** W trybie Moment jedyna wiadomość wpływająca na grę to
   `TAP {momentId, at}`, gdzie `at` to czas tapu w zegarze serwera. Klient nie wysyła kratek,
   oceny, odchylenia, wyniku Momentu ani stanu planszy. Kratki wybiera serwer według reguły
   z `docs/01-koncepcja.md#reguła-wyboru-kratki`. W trybie Szał klient wysyła co 100 ms `TAP {n}`:
   liczbę tapów z tej chwili, nic więcej (ADR 0009, `docs/adr/0009-tryb-szal-ciagle-tapowanie.md`).
   Serwer przyjmuje tylko liczbę całkowitą, obcina ją do 0–2 (`frenzyTapCount` w `server/src/tap.ts`)
   i każdy przyjęty tap zamienia w kratkę przez `claim`. Tapy poza walką i dogrywką ignoruje.
2. **Serwer ocenia i rozstrzyga.** Ocenę (PERFEKT / DOBRZE / OK / PUDŁO / FALSTART) liczy
   `gradeTap` na serwerze z `at` i `perfectAt`; Moment rozstrzyga `resolveMoment` po zamknięciu
   okna odbioru. Ocena pokazana od razu w kliencie to tylko podgląd; prawdą jest `MOMENT_RESULT`.
3. **Jeden tap na Moment.** Pierwszy przyjęty tap jest ostateczny, kolejne są ignorowane
   (nie nadpisują). Tap z nieistniejącym, przeszłym albo jeszcze nieogłoszonym `momentId` jest
   ignorowany.
4. **Wiarygodność czasu tapu.** `at` nie może być w przyszłości względem czasu odbioru ani starsze
   niż czas odbioru minus zmierzony RTT gracza minus margines (150 ms według
   `docs/02-architektura.md#moment-w-sieci`). Tap poza oknem liczy się jako PUDŁO. RTT mierzy
   serwer własnym pingiem (`PING` → `PONG`), nie bierze go od klienta, i ogranicza je z góry
   (`RTT_MAX_MS`), żeby opóźnianie odpowiedzi nie poszerzało okna. Reguły są w `server/src/tap.ts`
   (`validTap`, `rttEstimate`, `allowMessage`); każda ich zmiana ma test w `server/test/tap.test.ts`
   na tap z przyszłości i tap „cofnięty w czasie”, a `client/tool/online_smoke.dart` sprawdza
   na żywym serwerze, że tap z cofniętym czasem jest odrzucany.
5. **Harmonogram i ziarno należą do serwera.** Ziarno meczu losuje serwer; klient nie wybiera
   ziarna, prędkości okręgu ani chwili Momentu. Zapowiedź `MOMENT` przychodzi z wyprzedzeniem,
   więc znajomość `perfectAt` jest jawna z założenia: ochroną przed botem tapującym w `perfectAt`
   jest punkt 7, nie ukrywanie czasu.
6. **Ranking zmienia tylko serwer.** Tablice punktów (`moment_points`, `frenzy_points`, [ADR 0011](../../../docs/adr/0011-ranking-punktowy-roczny.md))
   aktualizuje serwer w `finish`, raz na mecz. Mecze z botem i prywatne (wyzwania) nie wpływają
   na ranking; flaga `private` i `botSigmaMs` są ustawiane przez serwer przy tworzeniu meczu,
   nie przez klienta. Walkower liczy serwer z ciszy gracza albo wyjścia z meczu, nie z wiadomości klienta.
7. **Statystyka zamiast natychmiastowego bana.** Serwer zapisuje odchylenia tapów; PERFEKT
   z odchyleniem < 5 ms w większości Momentów przez wiele meczów, albo rozkład odchyleń zbyt wąski
   jak na człowieka, daje flagę do przeglądu, nie automatyczny ban. W trybie Szał: najwyżej 12 tapów/s
   w oknie 1 s liczonym czasem serwera (`allowFrenzyTaps`), TAP ma osobny limit 12 wiadomości/s obok
   ogólnego 8/s, a zbyt równe odstępy paczek (`evenPacing`) dają jedną flagę na mecz w logu: id meczu
   i strona, bez userId, bez bana.
8. **Matchmaker i RPC nie wybierają strony ani wyniku.** Klient nie wybiera przeciwnika, strony
   (A/B), bazy, ziarna ani trybu rankingowego meczu prywatnego. Właściwości matchmakera walidujesz
   na serwerze, a dobór po ratingu czyta rating z serwera. Gracz nie może trafić sam na siebie
   (dwa urządzenia, jedno konto) w meczu rankingowym.
9. **Rozłączenie nie jest furtką.** Celowe rozłączenie przed przegranym Momentem nie anuluje go:
   Momenty rozłączonego liczą się jako PUDŁO, a po 10 s ciszy liczonej przez serwer od ostatniej
   wiadomości gracza jest walkower; celowe wyjście to walkower od razu ([ADR 0031](../../../docs/adr/0031-powrot-do-meczu.md)).
   Stan po powrocie (`SNAPSHOT`) nie zdradza ziarna, przyszłych Momentów ani tapu rywala, a drugi tap
   na ten sam Moment nadal się nie liczy. Rewanż nie resetuje wyniku poprzedniego meczu.
10. **Nagrody i zakupy** przyznaje tylko weryfikacja po stronie serwera (paragon, SSV reklam
    z dziennym limitem). Klient nie zgłasza „obejrzałem reklamę”.

## Przy review i implementacji pytaj

- Czy gracz może tę wartość ustawić sam (zmodyfikowany klient, własna wiadomość, skrypt)?
- Czy serwer może ją policzyć? Jeśli tak, niech liczy.
- Co się stanie, gdy ta sama wiadomość przyjdzie dwa razy, za wcześnie, za późno albo w złej fazie?
- Czy gracz z wysokim pingiem jest karany (za wąskie okno), a gracz kłamiący o czasie nagradzany
  (za szerokie)?
- Czy wynik zależy od czegoś spoza ziarna, stanu i znaczników czasu (zegar ściany, kolejność
  obiektu, `Math.random()` w zasadach)?
- Czy to dotyka rankingu, a mecz mógł być z botem albo prywatny?
