---
name: user-data-privacy
description: >
  Ochrona danych graczy w Paper Square Fighters: minimalizacja danych, RODO (prawo do usunięcia
  i wglądu), konta urządzenia w Nakamie, identyfikatory urządzeń, nick, brak danych osobowych
  w logach i analityce, zgoda na reklamy, sekrety. Użyj przy dodawaniu pól o graczu, logowania
  (urządzenie, Apple, Google), znajomych, wyzwań, push, analityki, reklam, logów i przy wszystkim,
  co zapisuje albo wysyła dane gracza.
---

# Dane graczy i prywatność

Gra trafi do App Store i Google Play, więc obowiązuje RODO oraz zasady sklepów dotyczące danych
(App Privacy w App Store, Data safety w Google Play). Zasada ogólna: zbieraj tylko to, czego gra
naprawdę potrzebuje, i daj graczowi to usunąć.

## Zasady

1. **Minimalizacja.** Do gry wystarcza konto urządzenia w Nakamie (`authenticateDevice`) i nick.
   Bez e-maila, imienia, lokalizacji, kontaktów i numeru telefonu. Identyfikator urządzenia
   generuj sam (losowy UUID zapisany w aplikacji), nie używaj identyfikatorów sprzętowych ani
   reklamowych jako ID konta. Kraj do rankingu krajowego tylko za zgodą i tylko jako kod kraju.
2. **Nick to treść od użytkownika:** limit długości, dozwolone znaki, filtr wulgaryzmów i
   unikalność sprawdzane na serwerze, zanim nick trafi do rankingu, listy znajomych albo ekranu
   przeciwnika.
3. **Każde nowe pole o graczu** (konto, metadane, storage, leaderboard) opisz w PR: po co jest,
   kto je widzi (tylko gracz, przeciwnik, znajomi, wszyscy w rankingu, tylko serwer), jak długo
   jest przechowywane.
4. **Prawo do usunięcia i wglądu.** Gra ma ścieżkę „Usuń konto” w Ustawieniach, zanim trafi do
   publicznego sklepu (Apple tego wymaga przy tworzeniu konta w aplikacji). Usunięcie przez RPC
   serwera kasuje konto Nakamy (`nk.accountDeleteId`) i wszystko, co jest do niego przypisane:
   storage, rekordy leaderboardów, znajomych, bilanse. Nowe miejsce z danymi gracza musi być
   objęte tą ścieżką. Eksport danych na prośbę gracza: `nk.accountExportId`.
5. **Widoczność dla innych graczy** tylko tego, co konieczne do gry: nick, awatar, liga i rating
   w lobby i rankingu, wynik meczu. Identyfikator urządzenia, powiązania z Apple/Google i dane
   z metadanych konta nie trafiają do przeciwnika.
6. **Logi i analityka bez danych osobowych:** bez tokenów sesji, identyfikatorów urządzeń, nicków
   w połączeniu z innymi danymi, adresów IP, całych payloadów i odpowiedzi. Dotyczy `logger.*`
   w `server/src` i `print`/`debugPrint` w kliencie (`nakama_service.dart`). Firebase Analytics
   i Crashlytics, gdy powstaną: zdarzenia gry bez danych osobowych.
7. **Na telefonie** token sesji i refresh token Nakamy oraz identyfikator urządzenia to dane
   gracza. Trzymaj je w bezpiecznym magazynie (Keychain / Keystore, np. `flutter_secure_storage`,
   gdy zostanie dodany), nie w logach ani w miejscach dostępnych dla innych aplikacji. W kliencie
   nie ma żadnych kluczy poza publicznym kluczem serwera.
8. **Sekrety** (klucze serwera Nakamy w produkcji, klucz HTTP runtime, hasła konsoli i bazy,
   klucze podpisywania aplikacji, klucze SSV reklam, FCM/APNs): tylko w konfiguracji serwera albo
   w sekretach CI, gdy powstanie. Nie wklejaj ich do PR, issue ani komentarzy.
9. **Usługi zewnętrzne** (AdMob, Firebase, FCM/APNs, Sign in with Apple, Google Sign-In) zbierają
   własne dane. Przed dodaniem opisz w PR, co wysyłają; to musi trafić do deklaracji w sklepach
   i do polityki prywatności. Reklamy: zgoda (UMP/CMP w UE, ATT na iOS) przed pierwszym żądaniem
   reklamy spersonalizowanej; bez zgody tylko reklamy niespersonalizowane.
10. **Dzieci.** Jeśli gra może trafić do dzieci, reklamy i dane podlegają dodatkowym zasadom
    (Families Policy, Kids Category, COPPA). Każda decyzja w tej sprawie należy do właściciela.

## Czerwone flagi w kodzie

- Nowe pole z e-mailem, numerem, lokalizacją albo sprzętowym identyfikatorem urządzenia.
- `logger.info(JSON.stringify(payload))`, `print(session)` / logowanie całych wiadomości.
- Identyfikator urządzenia albo `userId` przeciwnika wysyłany do drugiego klienta bez potrzeby.
- Dane gracza wysyłane do usługi zewnętrznej bez opisu w PR.
- Storage albo leaderboard z danymi gracza, którego nie obejmuje ścieżka usunięcia konta.
