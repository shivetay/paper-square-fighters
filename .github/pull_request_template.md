## Co

<!-- Co się zmienia z perspektywy gracza albo procesu. Tytuł PR po polsku, krótko. -->

## Jak sprawdzone

- [ ] Uruchomione kroki dotknięte zmianą (tabela „Weryfikacja” w `CLAUDE.md`) zielone
<!-- Co uruchomiono, a co pominięto i dlaczego. Czego nie dało się sprawdzić (telefon, odczucie tapu). -->

## Bezpieczeństwo

<!-- Obowiązkowe, gdy diff dotyka server/, client/lib/net/, logowania albo konfiguracji serwera
     (skill `security-review`). W pozostałych PR wystarczy „nie dotyczy”. -->

- [ ] Brak sekretów w diffie (klucze serwera, klucz HTTP runtime, hasła, keystore, `.env`)
- [ ] Wynik, plansza i ranking liczy serwer; klient wysyła tylko `{momentId, at}`
- [ ] Wiadomości od klienta walidowane na serwerze (typy, zakresy, częstotliwość)
- [ ] Nowe dane o graczu opisane niżej; brak danych osobowych i tokenów w logach

Co klient może, a czego nie (i jak to sprawdzono):

## Powiązane

<!-- Closes #N tylko wtedy, gdy merge domyka issue. Zależność od niescalonej gałęzi. -->
