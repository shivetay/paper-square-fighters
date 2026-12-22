# ADR 0003: Logowanie: konto urządzenia z powiązaniem Google i Apple

- **Status:** przyjęty 2026-12-21; najpierw Google na Androidzie, iOS (Google i Apple) odłożony
- **Data:** 2026-12-20
- **Issue:** #26

## Kontekst

`docs/02-architektura.md` (sekcja „Konta”) zakłada start bez rejestracji i opcjonalne powiązanie z Apple lub Google,
żeby nie stracić postępu i kosmetyków. Sklep App Store wymaga Sign in with Apple, gdy aplikacja oferuje inne
logowanie społecznościowe (wytyczna 4.8). Kosmetyki są płatne (ADR 0004), więc utrata konta to utrata zakupów.

## Decyzja

1. Start bez rejestracji przez `authenticateDevice` (bez zmian).
2. Gracz może powiązać konto z Google (Android) i z Apple (iOS, `linkApple`).
   - Klient wysyła ID token z pakietu `google_sign_in`. Nakama sprawdza go sama, bez własnego serwera logowania.
3. Na iOS, gdy oferujemy logowanie Google, oferujemy też Sign in with Apple (wytyczna 4.8).
4. Konfiguracja Google Cloud: identyfikatory klienta OAuth dla Androida z odciskiem SHA-1 klucza uploadu
   i klucza Play App Signing, oraz identyfikator klienta Web.
5. Odzyskanie konta na nowym urządzeniu: to samo powiązanie na nowym telefonie. Szczegóły dla Google:
   [ADR 0013](0013-powiazanie-konta-z-google.md).

## Rozważane opcje

- **Tylko konto urządzenia** (odrzucona): postęp i kosmetyki przepadają razem z telefonem.
- **Google lub Apple od początku** (odrzucona): tarcie przed pierwszym meczem.
- **Własny email i hasło** (odrzucona): więcej danych osobowych i obsługa haseł po stronie projektu.
- **Konto urządzenia z opcjonalnym powiązaniem Google i Apple** (wybrana).

## Konsekwencje

- Nowe zależności klienta: `google_sign_in` i `sign_in_with_apple`. Wymagają zgody właściciela (`CLAUDE.md`).
  Ten ADR jest tą prośbą.
- Prywatność (skill `user-data-privacy`): przechowujemy tylko identyfikator dostawcy. Email tylko wtedy,
  gdy jest to potrzebne. Usuwanie konta obejmuje też powiązanie.
- Dodatkowe konfiguracje w Google Cloud i Apple Developer, do zrobienia przed etapem 4.

## Dotknięte dokumenty

- `docs/02-architektura.md`: sekcja „Konta” z powiązaniem Google i Apple oraz wymogiem 4.8.
