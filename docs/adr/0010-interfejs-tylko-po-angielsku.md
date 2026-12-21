# ADR 0010: Interfejs gry tylko po angielsku

- **Status:** przyjęty
- **Data:** 2026-12-21
- **Issue:** brak

## Kontekst

Do tej pory `CLAUDE.md` kazał pisać teksty w UI po polsku, a klient, prototyp i etykiety ocen
(`PERFEKT!`, `DOBRZE`, `PUDŁO`) były po polsku. Właściciel chce, żeby cała aplikacja dla gracza była
tylko po angielsku. Gra ma trafić do sklepów poza Polską, a jeden język to mniej pracy przy każdym
nowym ekranie.

## Decyzja

1. **Wszystko, co widzi gracz, jest po angielsku:** ekrany klienta (`client/lib/`), komunikaty błędów
   pokazywane graczowi, etykiety ocen, prototyp w przeglądarce (`prototype/`) i opis w `pubspec.yaml`.
2. **Jeden język, bez systemu tłumaczeń.** Teksty są wpisane wprost w kod. Bez `intl`, plików ARB
   i wyboru języka w ustawieniach, dopóki nie ma drugiego języka.
3. **Reszta projektu zostaje po polsku:** komentarze w kodzie, dokumentacja w `docs/`, ADR-y,
   commity, PR-y, nazwy testów i logi serwera.
4. **Nazwy w grze po angielsku** (dokumentacja zostaje przy polskich terminach, a ta tabela je łączy):

   | Dokumentacja | UI |
   |---|---|
   | PERFEKT | PERFECT! |
   | DOBRZE | GOOD |
   | OK | OK |
   | PUDŁO | MISS |
   | FALSTART | FALSE START |
   | Szał (tryb) | Frenzy |
   | Moment | Moment |
   | Gotowy! | Ready! |
   | Szybki mecz | Quick match |
   | Trening (przycisk w menu) | Play vs bot |
   | Ustawienia | Settings |

## Rozważane opcje

- **Tylko angielski, wpisany w kod** (wybrany): najmniej pracy, jeden tekst na ekran.
- **Polski i angielski przez `intl` i ARB**: odrzucona na teraz. Każdy tekst w dwóch miejscach,
  a właściciel nie planuje drugiego języka.
- **Wybór języka w ustawieniach z jedną opcją**: odrzucona. Przełącznik bez wyboru nic nie daje.

## Konsekwencje

- Gracz widzi całą grę po angielsku, także w prototypie.
- Kod: tłumaczenie tekstów w `client/lib/`, `prototype/` i testach widżetów, które szukają tekstów.
  Bez zmian w zasadach gry i w protokole; serwer nie wysyła tekstów do gracza.
- Zasady pracy: `CLAUDE.md` mówi „teksty w UI po angielsku”. Komentarze dalej po polsku.
- Gdyby kiedyś doszedł drugi język, trzeba będzie przenieść teksty do ARB. Im więcej ekranów, tym drożej.

## Dotknięte dokumenty

- `CLAUDE.md`: reguła stylu kodu o języku UI.
- `docs/01-koncepcja.md`: odesłanie do tabeli nazw z tego ADR-u.
