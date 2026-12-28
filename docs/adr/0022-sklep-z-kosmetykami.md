# ADR 0022: Sklep z kosmetykami: awatary, emotki i kartki

- **Status:** przyjęty, uzupełniony przez [ADR 0036](0036-pakiety-stylistyczne.md) (pakiety, ceny i sprzedaż od pierwszego wydania)
- **Data:** 2026-12-23
- **Issue:** #38

## Kontekst

Właściciel chce płatnych kosmetyków i zakładki Shop z trzema grupami: awatary, emotki, plansze. Gra miała
8 darmowych awatarów i 6 szybkich wiadomości, ale w meczu online rywal ich nie widział. Nie było zapisu, co gracz
posiada. Płatności opisuje [ADR 0004](0004-platnosci-sklepy-i-reklamy-ssv.md).

## Decyzja

- **Trzy zmiany po kolei:** (1) sklep, posiadanie i wybór na serwerze, bez płatności; (2) rywal widzi awatar i emotki;
  (3) zakupy w Google Play. Do etapu 3 płatne rzeczy mają podpis „Coming soon”, bez ceny.
- **Płatności** włączamy dopiero po becie, gdy retencja D1 przekroczy 35% (`docs/03-monetyzacja.md`).
- **Awatary:** 4 darmowe (smile, glasses, headband, cap) i 14 płatnych: 4 dotąd darmowe i 10 nowych. Kto używa dawnego
  darmowego awatara w chwili zmiany, zachowuje go na zawsze.
- **Emotki:** 6 kategorii: powitanie, smutek, wyzwanie, śmieszna, pożegnanie, uznanie. Gracz ma 6 aktywnych, po jednej
  z każdej kategorii, i wybiera je w profilu. Darmowych jest 7 (dotychczasowe 6 i „Bring it on!”), płatnych 6.
- **Antyspam emotek** (zmiana 2): najwyżej 3 emotki w 10 s, potem przycisk się blokuje, aż zwolni się miejsce. Limit pilnuje
  też serwer.
- **Kartki:** kratka darmowa; linia, milimetrowa i karton płatne. Zmienia się tylko papier i linie. Kolory graczy, rozmiar
  pola i okrąg zostają. Kartkę widzi tylko jej właściciel. Od [ADR 0025](0025-motywy-gry.md) kartki działają tylko w motywie Notebook.
- **Sprzedaż** w zestawach kupowanych raz na zawsze, bez waluty w grze. Ceny emotek i kartek ustalimy przy zmianie 3.
- **Wejście:** przycisk „Shop” w menu pod „Groups”.

## Rozważane opcje

- **Dowolne 6 emotek** (odrzucona): lista w meczu nie miałaby stałego układu, a w pośpiechu trudniej trafić.
- **Wyciszanie rywala** (odrzucona): właściciel wybrał limit wysyłania.
- **Wszystkie dotychczasowe awatary za darmo** (odrzucona): właściciel chce 4 darmowych.
- **Waluta w grze** (odrzucona na start): zestawy są prostsze i czytelniejsze.

## Konsekwencje

- Serwer: `server/src/cosmetics.ts`, RPC `get_cosmetics` i `update_cosmetics`; `update_profile` odmawia nieposiadanego
  awatara (`not_owned`). Lista rzeczy jest też w `client/lib/net/cosmetics.dart` i musi być taka sama.
- Klient wybiera tylko z darmowych i posiadanych, a posiadanie zapisuje wyłącznie serwer. Zmodyfikowany klient może
  pokazać sobie płatną rzecz na własnym ekranie, ale serwer jej nie zapisze ani nie przekaże rywalowi.
- Wybór leży też na urządzeniu, więc działa offline. Przy otwarciu profilu albo sklepu trafia na serwer.
- W meczu serwer sam czyta awatar i posiadane rzeczy przy wejściu gracza. Awatary idą w `PHASE`, a emotki opcode'em
  12 `EMOTE`, tylko do rywala. Awatar widzi więc każdy, z kim gracz trafi do meczu. Emotek serwer nie zapisuje.
- Nowe dane gracza: posiadane rzeczy, 6 emotek i kartka. Widzi je tylko serwer i sam gracz. Znikają razem z kontem.
- Do rozstrzygnięcia przy zakupach: co z kupionymi rzeczami przy przejściu na profil z Google, które usuwa dotychczasowe
  konto ([ADR 0013](0013-powiazanie-konta-z-google.md)).

## Dotknięte dokumenty

- `docs/02-architektura.md`: RPC kosmetyków, opcode `EMOTE` i awatary w `PHASE`.
- `docs/03-monetyzacja.md`: tabela kosmetyków.
- `docs/04-roadmapa.md`: etap 6.
- `AGENTS.md`, `README.md`: mapa plików, status.
