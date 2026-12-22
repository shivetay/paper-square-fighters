# ADR 0013: Powiązanie konta z Google

- **Status:** przyjęty
- **Data:** 2026-12-22
- **Issue:** #26

## Kontekst

[ADR 0003](0003-logowanie-konto-urzadzenia-google-apple.md) wybrał konto urządzenia z opcjonalnym powiązaniem
Google na Androidzie. Zostały do ustalenia: co zrobić, gdy konto Google ma już inny profil, i jakie dane zapisać.
Wbudowane w Nakamę `LinkGoogle` i `AuthenticateGoogle` domyślnie importują e-mail i wpisują imię oraz zdjęcie
z Google w puste pola profilu, które widzą inni gracze. Wbudowane listy graczy (`GetUsers`, znajomi, grupy)
oddają też każdemu identyfikator konta Google.

## Decyzja

- **Google dopina gracz w profilu** (przycisk „Connect Google”). Bez tego gra działa jak dotąd.
- **Profili nie łączymy.** Gdy konto Google ma już inny profil, gra pokazuje jego nick i pyta, czy na niego przejść.
  Po zgodzie telefon przechodzi na zapisany profil, a dotychczasowy jest usuwany razem z punktami: bez urządzenia
  nikt by się do niego nie dostał. Bez zgody nic się nie zmienia.
- **Jedno konto Google na profil, bez zmiany i odpinania.** Profilu powiązanego z Google przełączenie nie usuwa.
- **Zapisujemy tylko identyfikator konta Google.** Bez e-maila, imienia i zdjęcia. Widzi go tylko serwer i właściciel konta.
- **Robi to serwer**, przez RPC `link_google` i `switch_to_google`. Wbudowane logowanie i dopinanie Google zostaje odrzucone.
- **Wbudowane listy graczy są zamknięte.** Nicki do rankingu daje RPC `get_nicks`.
- **Tokeny przyjmujemy tylko od naszej aplikacji** (`google_auth.client_ids`). Serwer bez tej listy odmawia.

## Rozważane opcje

- **Łączenie profili** (odrzucona): pozwala zsumować punkty z wielu kont.
- **Porzucenie starego profilu bez usuwania** (odrzucona): zostają dane i wiersz w rankingu, do których gracz nie ma dostępu.
- **Wbudowane API Nakamy** (odrzucona): importuje dane osobowe, a hook nie może tego wyłączyć dla zdjęcia i imienia.

## Konsekwencje

- Po przełączeniu stary telefon nadal ma dostęp do profilu.
- Lista znajomych (etap 3) potrzebuje własnego RPC, bo wbudowana jest zamknięta.
- Każdy klucz podpisujący aplikację wymaga klienta OAuth typu Android w projekcie Google Cloud
  `paper-square-fighters` i wpisu w `deploy/deploy.sh`. Na produkcji Google ruszy po pierwszym wgraniu AAB,
  gdy będzie znany klucz sklepu.
- Debug APK z GitHuba ma stały klucz (`ANDROID_DEBUG_KEYSTORE_BASE64`).
- Ekran zgody Google jest w trybie testowym: loguje się tylko lista użytkowników testowych. Przed otwarciem dla
  graczy trzeba go opublikować.
- `google_sign_in` wysyła dane do Google dopiero po naciśnięciu przycisku. Trzeba to ująć w polityce prywatności
  i w deklaracji Data safety.

## Dotknięte dokumenty

- `docs/02-architektura.md`: sekcja „Konta”.
- `docs/04-roadmapa.md`: etap 2.
- `docs/WYDANIE.md`, `deploy/README.md`: klucz debug i identyfikatory klientów.
