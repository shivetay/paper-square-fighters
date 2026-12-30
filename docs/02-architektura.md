# 02. Architektura techniczna

## Stack

| Warstwa | Technologia | Dlaczego |
|---|---|---|
| Klient | **Flutter** (Dart), iOS + Android z jednego kodu | Szybki rendering 2D, jeden zespół na dwie platformy |
| Rendering planszy | `CustomPainter` (bez silnika gier) | Siatka 13×18 (w Combo 19×26) nie potrzebuje Flame; mniej zależności |
| Backend | **Nakama** (open source, Heroic Labs) | Gotowy matchmaking, mecze realtime liczone na serwerze, rankingi, znajomi, konta |
| Logika meczu | Moduł TypeScript uruchamiany w Nakamie | Serwer jest jedynym źródłem prawdy |
| Baza | PostgreSQL (lub CockroachDB) na VPS, w prywatnej sieci Dockera | Wymagana przez Nakamę; zasady bezpieczeństwa: [ADR 0002](adr/0002-bezpieczenstwo-postgres-i-sekretow.md); nocne kopie poza VPS: [ADR 0030](adr/0030-kopie-zapasowe.md) |
| Hosting | VPS Hostinger (KVM) z Docker Compose: Nakama, PostgreSQL, Caddy (HTTPS); później Heroic Cloud | Tanio na starcie, dane w UE, prosta migracja; [ADR 0001](adr/0001-hosting-hostinger-vps.md), [deploy](../deploy/README.md), alarmy o awarii: [ADR 0032](adr/0032-alarmy-serwera.md). Klient łączy się z adresem spoza sieci lokalnej tylko po TLS na porcie 443 (`client/lib/net/server_endpoint.dart`) |
| Reklamy | Google AdMob, później mediacja AppLovin MAX | Banery w czterech miejscach na Androidzie, w debug testowe: [ADR 0016](adr/0016-reklamy-w-czterech-miejscach.md). Najpierw zgoda gracza: [ADR 0018](adr/0018-zgoda-na-reklamy.md); patrz też [monetyzacja](03-monetyzacja.md) |
| Zakupy | `in_app_purchase` + walidacja paragonów w Nakamie; uprawnienia zapisuje tylko serwer | Nakama ma wbudowaną walidację Apple/Google; [ADR 0004](adr/0004-platnosci-sklepy-i-reklamy-ssv.md). Pierwszy będzie „Bez reklam” ([ADR 0033](adr/0033-zakup-bez-reklam.md)), potem pakiety stylistyczne ([ADR 0036](adr/0036-pakiety-stylistyczne.md)) |
| Aktualizacje | Google Play In-App Updates (`in_app_update`), tylko release na Androidzie | Gra wymaga najnowszej wersji ze ścieżki gracza w sklepie; serwer nie sprawdza wersji: [ADR 0021](adr/0021-wymuszona-aktualizacja.md) |
| Raporty awarii | Firebase Crashlytics, za zgodą gracza, tylko release na Androidzie | Darmowe, łapie też błędy Darta: [ADR 0027](adr/0027-raporty-awarii-i-statystyki.md) |
| Statystyki | Własny serwer: dni aktywności i dzienne sumy (w planie) | Serwer i tak prowadzi mecze, bez kolejnego SDK śledzącego: [ADR 0027](adr/0027-raporty-awarii-i-statystyki.md) |

Alternatywa rozważona: **Supabase** (Realtime + Edge Functions). Prostsze, ale brak autorytatywnej pętli meczu na serwerze i matchmakingu. Trzeba by je pisać samemu, a w grze opartej na szybkości tapów to klucz do uczciwości.

## Model meczu: autorytatywny serwer

```
Klient A ──tap(t)──▶ ┐                    ┌──▶ stan planszy, Momenty ──▶ Klient A
                     ├─ Nakama match loop ─┤
Klient B ──tap(t)──▶ ┘   (10 ticków/s)     └──▶ stan planszy, Momenty ──▶ Klient B
```

- Serwer prowadzi zegar meczu: wzrost automatyczny (1 kratka co 0,6 s dla każdego gracza) i harmonogram Momentów (losowany z ziarna meczu, ten sam dla obu).
- Klient wysyła tylko zdarzenie „tap” z czasem tapu w zegarze serwera. Nie wysyła, którą kratkę zamalować.
- Serwer ocenia tap (PERFEKT/DOBRZE/OK/PUDŁO/FALSTART), rozstrzyga Moment po zamknięciu okna i rozsyła różnicę stanu.
- Klient od razu pokazuje animację tapu (wibracja, dźwięk), ale ocena i kolor kratek przychodzą z serwera.

### Moment w sieci

Ocena precyzji w milisekundach nie może zależeć od pingu, więc:

1. **Synchronizacja zegara.** Po wejściu do meczu klient wysyła kilka pingów (`SYNC`, opcode 6) i wylicza przesunięcie zegara względem serwera metodą NTP (mediana z 5–8 próbek, korekta co kilka sekund).
2. **Zapowiedź z wyprzedzeniem.** Serwer ogłasza Moment (`MOMENT`, opcode 7) co najmniej **500 ms przed** startem okręgu: `{id, startAt, perfectAt, durationMs}` w czasie serwera. Klient animuje okrąg według swojego zsynchronizowanego zegara, więc obaj gracze widzą to samo w tej samej chwili, niezależnie od pingu.
3. **Tap ze znacznikiem czasu.** Klient wysyła `TAP {momentId, at}`, gdzie `at` to czas tapu w zegarze serwera (z dokładnością do ramki ekranu, mierzony w `onTapDown`).
4. **Okno odbioru.** Serwer czeka na tapy do `perfectAt + 200 ms + 250 ms` (margines na transport), potem rozstrzyga i rozsyła `MOMENT_RESULT` (opcode 8).
5. **Weryfikacja wiarygodności.** Serwer odrzuca `at`, które jest w przyszłości względem czasu odbioru (tolerancja 25 ms na błąd synchronizacji) albo starsze niż czas odbioru minus zmierzony RTT minus 150 ms. Taki tap liczy się jako PUDŁO. RTT mierzy serwer pingiem co sekundę (`PING` → `PONG`), mediana z 5 ostatnich próbek, najwyżej 300 ms. Tap liczy się tylko dla ogłoszonego, jeszcze nierozstrzygniętego Momentu. Od jednego gracza serwer przyjmuje najwyżej 8 wiadomości na sekundę po 128 bajtów (TAP w trybie Szał ma osobny limit 12/s, [ADR 0009](adr/0009-tryb-szal-ciagle-tapowanie.md)). Reguły: `server/src/tap.ts`.
6. **Kto wchodzi do meczu.** Mecz z matchmakera wpuszcza tylko sparowanych graczy, a mecz z botem tylko swojego twórcę. Wyzwanie z linku wpuszcza tylko dwóch graczy z pokoju ([ADR 0029](adr/0029-wyzwanie-przez-link.md)). Mecz bez listy graczy nie wpuszcza nikogo.

### Opcodes

| Kod | Kierunek | Treść |
|---|---|---|
| 1 `TAP` | klient → serwer | `{momentId, at}`; w trybie Szał `{n}`: liczba tapów z ostatnich 100 ms, 0–2 (obcina do zakresu, wartość nie będącą liczbą całkowitą odrzuca), co 100 ms ([ADR 0009](adr/0009-tryb-szal-ciagle-tapowanie.md)) |
| 2 `STATE_DELTA` | serwer → klienci | `{t, changes:[[x,y,owner]], scores:[a,b]}` |
| 3 `PHASE` | serwer → klienci | `ready` / `countdown` / `fight` / `final` (Moment) / `overtime` (Szał, dogrywka przy remisie) / `end` + czas; `dropped` + `requeue` (mecz przepadł). `avatars: {<userId>: numer}` to awatary graczy ([ADR 0022](adr/0022-sklep-z-kosmetykami.md)), a `pens: {<userId>: nazwa}` ich style rysowania ([ADR 0023](adr/0023-plansze-i-style-rysowania.md)) |
| 4 `RESULT` | serwer → klienci | zwycięzca, powód (`ko`/`cells`/`final`/`draw`/`forfeit`), w meczu rankingowym pole `points: {<userId>: {gained, total, blocked?}}`; `blocked` (`pair_limit`/`flagged`) mówi, czemu mecz nie dał punktów ([ADR 0011](adr/0011-ranking-punktowy-roczny.md)) |
| 5 `REMATCH` | klient ↔ serwer | prośba o rewanż |
| 6 `SYNC` | klient ↔ serwer | `{c}` → `{c, s}` (czas klienta, czas serwera) |
| 7 `MOMENT` | serwer → klienci | `{id, startAt, perfectAt, durationMs, power}` |
| 8 `MOMENT_RESULT` | serwer → klienci | `{id, grades:{A,B}, offsets:{A,B}, winner, cells, combo?:{A,B}}`; `cells` to liczba kratek zamalowanych przez zwycięzcę ([ADR 0008](adr/0008-wzrost-rzedami-od-bazy.md)); `combo` tylko w trybie Combo: mnożnik (1, 2, 4, 8), który dostanie następny PERFECT danej strony ([ADR 0019](adr/0019-tryb-combo.md)) |
| 9 `PING` | serwer → klient | `{s}`: pomiar RTT po stronie serwera |
| 10 `PONG` | klient → serwer | `{s}` odesłane od razu |
| 11 `READY` | klient ↔ serwer | klient bez treści: „Gotowy!” (raz, tylko w fazie `ready`); serwer `{ready: userId[]}` |
| 12 `EMOTE` | klient → serwer → rywal | `{emote}`: nazwa z gotowej listy, od startu odliczania. Serwer przekazuje tylko darmowe i posiadane, najwyżej 3 w 10 s (z zapasem 0,5 s na sieć); reszta po cichu przepada ([ADR 0022](adr/0022-sklep-z-kosmetykami.md)) |
| 13 `SNAPSHOT` | serwer → wracający gracz | pola `PHASE` oraz `{leftMs, cells, scores, moment, rivalAway, combo?}`: pełny stan meczu. `cells` to cyfra na kratkę (0 pusta, 1 = A, 2 = B), rzędami od góry; `moment` to trwający Moment jak w opcode 7 z polem `tapped` albo `null` ([ADR 0031](adr/0031-powrot-do-meczu.md)) |
| 14 `RIVAL` | serwer → rywal | `{away}`: przeciwnik stracił połączenie albo wrócił ([ADR 0031](adr/0031-powrot-do-meczu.md)) |

### Potwierdzenie gotowości

Mecz z matchmakera zaczyna się fazą `ready`: 5 s na „Gotowy!” (`READY`). Gdy obaj potwierdzą, zaczyna się
odliczanie. Bez potwierdzenia obu, po wyjściu w tej fazie albo gdy sparowany gracz nie wejdzie do meczu
w 10 s, mecz przepada bez wyniku i walkowera (`PHASE dropped`). Do kolejki wraca ten, kto potwierdził
(albo został), reszta do menu. Mecz z botem i wyzwanie startują bez tej fazy ([ADR 0006](adr/0006-potwierdzenie-gotowosci-przed-meczem.md)).

### Rozłączenie

Zasady od startu odliczania ([ADR 0031](adr/0031-powrot-do-meczu.md)):

- Serwer liczy ciszę od ostatniej wiadomości z bieżącej sesji gracza (`PONG` przychodzi co sekundę), nie od `matchLeave`, które przy braku zasięgu przychodzi po ok. 25 s. Cisza sprzed odliczania się nie liczy.
- Do 10 s ciszy mecz trwa: Momenty nieobecnego liczą się jako PUDŁO, a w Szale nie przybywa mu kratek.
- Powyżej 10 s albo po celowym wyjściu (od razu): walkower dla przeciwnika. Gdy obaj zamilkli w odstępie poniżej 1 s i żaden nie wrócił, remis.
- Aplikacja po 2,5 s bez `PING` sama wraca nową sesją i dostaje `SNAPSHOT`. Wiadomości i `matchLeave` ze starej sesji serwer pomija.
- Rywal dostaje `RIVAL` po 3 s ciszy albo od razu po zerwaniu połączenia, a potem po powrocie.

## Antycheat

- Logika wyłącznie na serwerze; klient nie może „wysłać planszy” ani wybrać kratki.
- Moment: jeden tap na Moment (kolejne ignorowane), kontrola wiarygodności znacznika czasu względem RTT.
- Statystyka podejrzanych wzorców: np. PERFEKT z odchyleniem < 5 ms w większości Momentów przez wiele meczów oznacza flagę do przeglądu, nie automatyczny ban.
- Tryb Szał: limit 12 tapów/s na gracza (okno przesuwne 1 s), nadmiar odrzucany po cichu. Flaga do przeglądu (log: id meczu i strona, bez danych osobowych) przy zbyt równych odstępach między paczkami i tapami; bez automatycznego bana ([ADR 0009](adr/0009-tryb-szal-ciagle-tapowanie.md)).
- Tryb Combo: kontrola tapów jak w Momencie. Seria mnoży siłę, więc same PERFEKT-y dają oszustowi więcej niż w Momencie ([ADR 0019](adr/0019-tryb-combo.md)).
- Walidacja zakupów po stronie serwera.

## Ranking

Tablica punktów, nie rating ([ADR 0011](adr/0011-ranking-punktowy-roczny.md)).

- Punkty za mecz z matchmakera (dwóch ludzi): wygrana 3, remis 1, przegrana i walkower 0. Wynik nigdy nie spada.
- Mecz z botem, wyzwanie (prywatny) i mecz `dropped` nie dają punktów.
- Ta sama para graczy dostaje punkty najwyżej za 3 mecze na dobę; kolejne rozgrywają się bez punktów.
  Licznik jest osobny dla każdej tablicy i liczony w oknie kroczącym 24 h. Historia par leży w storage
  `ranking_pairs` należącym do serwera (`permissionRead: 0`, `permissionWrite: 0`), klucz to tryb i posortowane userId.
- Mecz Szału z flagą autoklikera nie daje punktów nikomu; log do przeglądu bez danych osobowych.
- Rankingi Nakamy (`leaderboards`), osobne dla trybów, operator `incr`, sortowanie malejąco:
  - `moment_points` — tryb Moment.
  - `frenzy_points` — tryb Szał.
  - `combo_points` — tryb Combo ([ADR 0019](adr/0019-tryb-combo.md)).
  - Wszystkie zerowane raz w roku harmonogramem `0 23 31 12 * 2027-2099` (UTC), czyli o północy z 31.12 na 01.01 czasu polskiego. Pierwszy raz na koniec 2027 ([ADR 0035](adr/0035-ranking-bez-zerowania-2026.md)). Każdy zaczyna rok od 0.
- Remis punktowy: wyżej więcej wygranych (`subscore` = liczba wygranych); przy równej liczbie wygranych wyżej ten, kto pierwszy doszedł do wyniku.
- Zapis tylko przez serwer w `finish`, raz na mecz (`server/src/ranking.ts`). Błąd zapisu nie przerywa meczu: `RESULT` idzie wtedy bez `points`.
- Klient czyta tablice wprost przez API Nakamy (odczyt leaderboardu jest publiczny, zapis do tablic authoritative tylko z serwera), bez osobnego RPC.
- **Hall of Fame** ([ADR 0024](adr/0024-hall-of-fame.md)): przy zerowaniu serwer zapisuje top 10 roku każdego trybu (`server/src/hall_of_fame.ts`, storage bez odczytu i zapisu dla klienta), a po przestoju dopisuje ostatni rok przy starcie. Wpis znika razem z kontem gracza. RPC `get_hall_of_fame` → `{moment, frenzy, combo: [{year, nick, mine}]}`, tylko numery 1.
- Matchmaking bez rankingu: pierwszy wolny rywal z kolejki (#15). Po 10 s bot.
- Połączenie zerwane w trakcie szukania: aplikacja loguje się od nowa i wraca do kolejki, a 10 s liczy się dalej. Gdy rywal był już znaleziony, wchodzi najpierw do tego meczu (serwer czeka 10 s). Połączenie, które milczy bez błędu, wychodzi na jaw dopiero przy żądaniu po końcu kolejki (limit 5 s). Gdy sieć nie wraca przez ok. 10 s, pokazuje „No connection”. Zgłoszenie wyklucza własne konto (`-properties.player`), bo serwer jeszcze przez chwilę trzyma poprzednie.
- Brak sezonów i lig. Glicko-2 i dobór po ratingu odrzucone.

## Energia

- Szybki mecz z człowiekiem kosztuje 1 z 25, jedna wraca co 20 minut ([ADR 0017](adr/0017-energia.md)). Limit działa na serwerze z `--runtime.env ENERGY=on`.
- `get_energy` → `{enabled: true, energy, max, nextInMs}` albo `{enabled: false}`, gdy serwer nie ma limitu.
- Wejście do kolejki bez energii serwer odrzuca. Opłatę pobiera pętla meczu na starcie odliczania, od obu graczy w jednej transakcji.
- Stan leży w storage gracza (kolekcja `energy`, bez odczytu i zapisu dla klienta).
- Klient nie zapisuje ani nie kasuje storage: serwer odrzuca `WriteStorageObjects` i `DeleteStorageObjects`.

## Grupy, znajomi i wyzwania

- **Grupy** ([ADR 0014](adr/0014-grupy-graczy.md)): gracz zakłada grupę albo wchodzi kodem; 10 miejsc i stałe pakiety po 6, najwyżej 100 ([ADR 0034](adr/0034-dodatkowe-miejsca-w-grupie.md); miejsca za reklamę w planie), do 5 grup na gracza. Grupa pokazuje tylko graczy i wyniki, bez czatu. RPC (tożsamość z sesji, grupa widoczna tylko dla członków):
  - `list_groups` → `{groups: [{id, name, members, owner}]}`.
  - `get_group` `{id}`, `create_group` `{name}`, `join_group` `{code}`, `update_group` `{id, name | newCode | kick}` (tylko właściciel) → `{id, name, code, owner, limit, members: [{userId, nick}], ranking, tournaments}`.
  - `leave_group` `{id}`, `delete_group` `{id}` (tylko właściciel) → `{}`.
  - Odmowa: `{error: invalid | profanity | limit | full | not_found | not_owner}`.
- **Limit miejsc** serwer liczy z pakietów grupy (kolekcja `group_places`: same skróty tokenów, bez kupujących). `maxCount` w Nakamie to osobny zapis, który serwer wyrównuje przy odczycie grupy i przed wejściem gracza. Baza nie przyjmie `maxCount` mniejszego niż liczba członków, więc po zwrocie jest on równy liczbie obecnych, a nowych zatrzymuje porównanie z limitem.
- Wbudowane API grup i czatu Nakamy jest zamknięte.
- **Ranking grupy**: `get_group` zwraca `ranking: {moment, frenzy, combo: [{userId, points, wins}]}` w kolejności miejsc. Punkty zapisuje tylko serwer na koniec meczu z parametrem `group` (kolekcja `group_points`, jeden obiekt na tryb i grupę, bez odczytu dla klienta). Taki mecz nie zmienia rankingu globalnego.
- **Turniej w grupie** ([ADR 0015](adr/0015-turniej-w-grupie.md)): RPC `group_tournament` `{id, action?: create | join | leave | start, mode?}` → `{current, last, nicks}` (nicki tylko graczy z drabinek); bez `action` tylko odczyt, klient woła go co 2 s. Gra najwyżej 10 osób, także w większej grupie. Odmowa: `{error: busy | no_tournament | full | started | not_creator | too_few | invalid | not_found}`. Stan leży w kolekcji `group_tournaments` (jeden obiekt na grupę, bez odczytu dla klienta). Mecze par tworzy serwer z parametrami `group` i `tournament`; `matchId` dostaje tylko para, która go gra. Mecz czeka na obu graczy 15 s (SYNC i PING działają już wtedy) i sam zgłasza wynik do drabinki.
- Wyzwania 1 na 1 w grupie (#80): jeszcze niezrobione.
- **Znajomi** ([ADR 0026](adr/0026-znajomi.md)): zaproszenie po dokładnym nicku, relacje trzyma Nakama, wbudowane API znajomych jest zamknięte.
  - `list_friends` → `{friends, received, sent}`, każde to `[{userId, nick, avatar}]`.
  - `update_friends` `{action: invite, nick}` albo `{action: accept | remove | block, userId}` → to samo co `list_friends`. Odmowa: `{error: invalid | not_found | self | already | limit | sent_limit | unavailable}`.
  - `add_group_friend` `{id, userId}` (każdy członek, tylko własny znajomy) → grupa jak `get_group`. Dodatkowe odmowy: `not_friend | friend_limit`.
- **Wyzwanie przez link** ([ADR 0029](adr/0029-wyzwanie-przez-link.md), #23; otwieranie gry z linku do sprawdzenia w wersji z Google Play): link `https://paperfighters.com/c/<kod>` prowadzi do pokoju ważnego 24 godziny. Otwiera aplikację (App Links, iOS później) albo stronę z kodem i linkiem do sklepu, jeśli gry nie ma.
  - Ekran pokoju odpytuje serwer co 2 s, a obecność wygasa po 5 s. Serwer tworzy mecz dopiero, gdy obaj gracze są w pokoju; tak samo działa rewanż.
  - Limit: jeden aktywny pokój i 10 nowych na godzinę na gracza.
  - RPC: `create_room {mode}` (nowy pokój, stary kod przestaje działać), `get_room` (własny pokój dla menu, bez obecności) i `enter_room {code, done?, look?}` (odpytanie co 2 s, ustawia obecność na 5 s). `done` to mecz, który gracz ma za sobą: serwer oddaje bieżący, dopóki gracz go tak nie zgłosi, a rewanż tworzy, gdy zgłosili go obaj obecni i poprzedni mecz się skończył. `look` podgląda pokój bez obecności, na czas karteczek samouczka.
  - Zły, wygasły i zastąpiony kod oraz blokada między graczami dają tę samą odpowiedź `not_found`.
  - Stan w storage bez dostępu dla klienta: jeden pokój i jeden kod na autora, zapis z wersją. Usunięcie konta autora kasuje oba.
  - Mecz z pokoju znika po 15 s, gdy ktoś nie wszedł, a czekający wraca do pokoju.
- Powiadomienie push do znajomego (Nakama notifications + FCM/APNs).
- Bilans z każdym znajomym (np. „Ty 12 : 9 Marek”) zapisywany w storage Nakamy.

## Konta

- Start bez rejestracji: konto urządzenia (`authenticateDevice`), trwałe: losowy identyfikator w Keychain / Keystore ([ADR 0012](adr/0012-nick-awatar-i-usuwanie-konta.md)).
- Opcjonalne powiązanie z Google (Android) i Apple (iOS), żeby nie stracić postępu i kosmetyków. Gdy na iOS jest logowanie Google, jest też Sign in with Apple (wytyczna App Store 4.8) ([ADR 0003](adr/0003-logowanie-konto-urzadzenia-google-apple.md)).
- Nick losowy na start, do zmiany raz na 7 dni; unikalny bez względu na wielkość liter, filtrowany pod kątem wulgaryzmów.
- RPC (tylko własne konto): `get_profile` → `{nick, avatar, nextNickAt, google}`; `update_profile` `{nick?, avatar?}` → profil albo `{error: invalid | profanity | taken | cooldown | not_owned}`; `delete_account`.
- Kosmetyki ([ADR 0022](adr/0022-sklep-z-kosmetykami.md)): `get_cosmetics` → `{owned, emotes, board, pen, theme}`; `update_cosmetics` `{emotes?, board?, pen?, theme?}` → to samo albo `{error: invalid | not_owned}`. `emotes` to 6 nazw, po jednej z każdej kategorii, a `pen` to styl rysowania ([ADR 0023](adr/0023-plansze-i-style-rysowania.md)). `theme` to motyw całej gry: `notebook`, `chalkboard`, `wood`, `brick` ([ADR 0025](adr/0025-motywy-gry.md)); nie trafia do `PHASE`. Posiadanie (`owned`) ustala tylko serwer: rzeczy zapisane graczowi i, przy każdym odczycie, zawartość jego pakietów.
- Zakup „Bez reklam” ([ADR 0033](adr/0033-zakup-bez-reklam.md)): `get_purchases` → `{available, removeAds, packs}`; `claim_purchase` `{product: "remove_ads", token, restore?}` → `{removeAds: true}` albo `{error: unavailable | invalid | pending | refunded | in_use | later}`. Serwer pyta Google o każdy nowy token (do 10 prób na minutę na gracza), zakup kilku sztuk naraz albo z identyfikatorem konta, którego gra nie wysyła, odrzuca jako `invalid`, a w storage trzyma tylko jego skrót. Z zakupu korzysta jeden profil; przenosi go tylko `restore: true`. Zwrot przychodzi powiadomieniem Google i zabiera uprawnienie obecnemu profilowi. Klient potwierdza zakup w sklepie dopiero po odpowiedzi serwera. Wbudowane API zakupów i subskrypcji serwer odrzuca.
- Pakiety stylistyczne ([ADR 0036](adr/0036-pakiety-stylistyczne.md)): 8 produktów na zasadach „Bez reklam”. `claim_purchase` `{product, token, restore?}` → `{pack: <product>}` albo te same błędy, a `packs` w `get_purchases` to pakiety gracza. Po zwrocie albo przeniesieniu awatar z pakietu wraca na pierwszy darmowy, a kartka, styl, motyw i emotki na darmowe, chyba że gracz ma je z innego źródła.
- Zakup 6 miejsc w grupie ([ADR 0034](adr/0034-dodatkowe-miejsca-w-grupie.md)): `claim_purchase` `{product: "group_places_6", token, groupId}` od dowolnego członka → `{limit}` albo `{error: unavailable | invalid | pending | refunded | not_found | limit | used | later}`. Token daje jeden pakiet jednej grupie na zawsze, także po jej skasowaniu; ponowne zgłoszenie niczego nie dodaje. Gdy grupa zniknie, zanim zgłoszenie się skończy, odpowiedzią jest `not_found`, a token zostaje wolny. Zwrot zabiera pakiet grupie, a członkowie zostają. Nakama pomija zwrot zakupu bez istniejącego profilu, więc zakupy grup zapisujemy na stałe konto `system.group_places`, a nie na kupującego: usunięcie konta gracza niczego nie zmienia. Tego konta nie wolno usuwać w konsoli. Klient zużywa zakup w sklepie dopiero po zgodzie serwera. Przy `not_found` i `limit` go nie zużywa i gracz może użyć go w innej grupie.
- Google ([ADR 0013](adr/0013-powiazanie-konta-z-google.md)): `link_google` `{token}` → profil albo `{error: unavailable | token | in_use | already_linked, nick?}`; `switch_to_google` `{token}` przenosi urządzenie na zapisany profil i usuwa dotychczasowy. Serwer zapisuje tylko identyfikator konta Google.
- `get_nicks` `{ids}` → `{<userId>: nick}`, do 100 graczy. Wbudowane listy graczy i znajomych są zamknięte, bo oddają identyfikator konta Google.
- Wbudowane `UpdateAccount`, `DeleteAccount` i logowanie inne niż kontem urządzenia serwer odrzuca.
- `delete_account` kasuje konto, storage gracza, rekordy tablic i historię par oraz wychodzi z grup (z punktami i drabinkami turniejów) i zamyka pokój wyzwania. Nowe dane gracza trzeba tam dopisać.

## Struktura repo

```
client/
  lib/
    main.dart            punkt wejścia, ekran gry (szkielet)
    game/board.dart      model planszy (logika do treningu offline i bota)
    game/moment.dart     ocena tapu i rozstrzyganie Momentu
    game/frenzy.dart     zasady trybu Szał (port frenzy.ts)
  pubspec.yaml
server/
  src/main.ts            rejestracja modułu, RPC, leaderboardy
  src/match.ts           pętla meczu (autorytatywna): wzrost, Momenty, fazy
  src/moment.ts          ocena tapu i rozstrzyganie Momentu (czysta logika)
  src/board.ts           zasady planszy (czysta logika, testowalna)
  src/frenzy.ts          zasady trybu Szał (czysta logika)
  src/combo.ts           zasady trybu Combo: seria PERFECT, mnożnik, plansza A3 ([ADR 0019](adr/0019-tryb-combo.md))
  src/energy.ts          energia: odnawianie, opłata za mecz
  src/groups.ts          grupy graczy: kod, członkowie, właściciel
  src/room.ts            wyzwanie przez link: pokój, para, rewanż
  src/codes.ts           kody grup i pokoi
  src/friends.ts         znajomi: zaproszenia, przyjęcie, blokada
  src/group_ranking.ts   punkty i tabela grupy
  src/tournament.ts      turniej w grupie: poczekalnia, drabinka, awans
  src/tap.ts             walidacja tapów i limity wiadomości
  package.json, tsconfig.json
docker-compose.yml       Nakama + PostgreSQL lokalnie
deploy/                  serwery na VPS: produkcja i testy, Caddy, kopie zapasowe, alarmy, skrypt wdrożenia
```

Logika planszy i Momentu istnieje w dwóch językach (TS na serwerze, Dart w kliencie dla trybu treningowego offline). Obie implementacje testujemy tym samym zestawem przypadków w JSON (`/shared/board-cases.json`, etap 1).

## Koszty startowe (szacunek)

| Pozycja | Koszt |
|---|---|
| Apple Developer Program | 99 USD / rok |
| Google Play Console | 25 USD jednorazowo |
| VPS pod Nakamę: Hostinger KVM 2 (2 vCPU, 8 GB) | ok. 876 zł / rok przy odnowieniu ([ADR 0001](adr/0001-hosting-hostinger-vps.md)) |
| Domena `paperfighters.com` (strona, serwer, linki wyzwań) | ok. 50 zł / rok |

Szacunek, nie pomiar: jedna instancja Nakamy na KVM 2 obsłuży kilka setek równoczesnych meczów 1v1 przy 10 Hz (ok. 500–1000 graczy online). Do potwierdzenia testem obciążeniowym przed wydaniem ([ADR 0001](adr/0001-hosting-hostinger-vps.md)).
