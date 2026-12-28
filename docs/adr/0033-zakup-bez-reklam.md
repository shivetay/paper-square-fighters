# ADR 0033: Zakup „Bez reklam” jako pierwszy zakup w grze

- **Status:** przyjęty
- **Data:** 2026-12-28
- **Issue:** #34, #39

## Kontekst

Gra ma cztery banery ([ADR 0016](0016-reklamy-w-czterech-miejscach.md)), a zakupów nie ma wcale. Drogę płatności
opisał [ADR 0004](0004-platnosci-sklepy-i-reklamy-ssv.md): sklep, walidacja w Nakamie, uprawnienie zapisuje tylko serwer.
`docs/03-monetyzacja.md` odkładał płatności na czas po becie, gdy D1 > 35%.

Nakama 3.43 odrzuca zakupy anulowane i oczekujące. Zapisany zakup zostaje jednak przy pierwszym profilu, także gdy
później zweryfikuje go inny, a w odpowiedzi jest identyfikator pytającego. Kto korzysta z zakupu, musi więc
pilnować nasz serwer.

## Decyzja

- **Produkt:** `remove_ads`, jednorazowy, 14,99 zł. Znikają wszystkie cztery banery, a gra nie pyta o zgodę na reklamy
  i nie uruchamia ich SDK. Reklamy za nagrodę, jeśli powstaną, zostają dobrowolne.
- **Najpierw Android.** iOS czeka, bo wydanie na iOS nie ma jeszcze reklam.
- **Zakup należy do konta Google Play**, a korzysta z niego jeden profil gry naraz. „Restore purchases” w sklepie
  przenosi go na obecny profil, np. po zmianie telefonu, usunięciu konta albo przejściu na profil z Google.
  Gra przenosi zakup tylko na prośbę gracza, żeby dwa telefony nie odbierały go sobie nawzajem.
- **Serwer potwierdza każdy zakup** w Google, zanim zapisze uprawnienie. Klient potwierdza zakup w sklepie dopiero po
  odpowiedzi serwera, a niepotwierdzony (np. zerwana sieć) dokańcza przy następnym starcie. Zakup niepotwierdzony
  w 3 dni Google zwraca sam.
- **Zwrot pieniędzy** zabiera uprawnienie i reklamy wracają. Serwer dowiaduje się o nim z powiadomień Google.
- **Cenę pokazuje Google Play**, gra nie ma jej w kodzie.
- **Wyjątek od progu D1 > 35%:** „Bez reklam” sprawdzamy na teście zamkniętym i włączamy przy pierwszym wydaniu, ale go
  nie wstrzymujemy. Pozostałe zakupy nadal czekają na próg, poza miejscami w grupie
  ([ADR 0034](0034-dodatkowe-miejsca-w-grupie.md)).
- **Wyłączone, dopóki serwer nie ma kluczy Google.** Bez nich sklep pokazuje „Coming soon”.
- **Regulamin i polityka prywatności** zmieniają się razem z włączeniem zakupu, nie wcześniej.

## Rozważane opcje

- **Zakup przypisany na stałe do profilu gry** (odrzucona): gracz bez konta Google w grze traciłby go z telefonem.
- **Przenoszenie zakupu przy każdym starcie** (odrzucona): dwa telefony z jednym kontem Google odbierałyby go sobie.
- **Klient sam ukrywa reklamy na podstawie sklepu** (odrzucona): serwer przestaje być źródłem prawdy, a następne zakupy
  i tak go potrzebują.
- **Czekanie do D1 > 35%** (odrzucona dla tego zakupu): nie wpływa na grę, a daje wyjście graczom, których drażnią reklamy.

## Konsekwencje

- Nowa zależność `in_app_purchase`, na którą właściciel się zgodził.
- Serwer zapisuje token zakupu i to, który profil z niego korzysta. Usunięcie konta usuwa to powiązanie. Nakama zostawia
  sam zapis zakupu bez gracza, żeby nie dało się go użyć ponownie; musi to opisywać polityka prywatności.
- Klient pamięta uprawnienie na telefonie, żeby nie pokazać reklam bez sieci. Oszustwo w tym miejscu ukrywa tylko reklamy.
- Klucz konta serwisowego Google jest wyłącznie na serwerze, poza repozytorium.
- Właściciel zakłada profil płatności, produkt, konto serwisowe i powiadomienia w Google.

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz Zakupy.
- `docs/03-monetyzacja.md`: źródła, ceny i kolejność wdrażania.
- `docs/04-roadmapa.md`: etapy 5 i 6.
- `docs/adr/0004-platnosci-sklepy-i-reklamy-ssv.md`: status.
