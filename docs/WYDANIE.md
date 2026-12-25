# Wydanie aplikacji (Android)

Jak powstaje wersja do testów i wersja do Google Play. iOS (TestFlight) dojdzie osobno. Decyzja:
[ADR 0005](adr/0005-wydania-android-test-wewnetrzny.md).

## Co powstaje

| Build | Identyfikator | Serwer | Podpis | Dokąd trafia |
|---|---|---|---|---|
| Debug APK | `com.papersquare.paper_square_fighters.debug`, nazwa „PSF debug” | `NAKAMA_HOST_TEST` | stały klucz debug (sekret) | Dysk Google (folder `debug_apk`) i artefakt Actions, tylko na żądanie |
| AAB | `com.papersquare.paper_square_fighters` | `NAKAMA_HOST` | klucz wysyłania (upload key) | test wewnętrzny w Google Play |

Pusta zmienna zostawia domyślny adres z `defaultHost()` w `client/lib/menu_screen.dart` (na Androidzie
`10.0.2.2`, czyli komputer widziany z emulatora). Adres da się zmienić w ustawieniach tylko w debug APK;
w AAB tego pola nie ma, więc wersja na Google Play potrzebuje ustawionego `NAKAMA_HOST`.

Z adresem z internetu aplikacja łączy się tylko po TLS (port 443) i z kluczem `NAKAMA_SERVER_KEY`; bez TLS
i z `defaultkey` działa wyłącznie adres lokalny (`client/lib/net/server_endpoint.dart`).

Debug APK instaluje się obok wersji ze sklepu. Jest w trybie debug Fluttera, więc działa wolniej:
nadaje się do sprawdzenia ekranów i połączenia, a nie do oceny płynności i odczucia tapu. To sprawdzasz
na wersji z testu wewnętrznego.

Wersja jest w `client/pubspec.yaml` jako `X.Y.Z+N`, gdzie `N` (versionCode) = `MAJOR*10000 + MINOR*100 + PATCH`.
Pilnuje tego `tools/version.py`, a CI sprawdza zgodność z `CHANGELOG.md`.

## Przebieg wydania

1. **Actions → Przygotuj wydanie → Run workflow**, wersja `patch`, `minor`, `major` albo `X.Y.Z`.
   Workflow podbija wersję w `pubspec.yaml`, dopisuje do `CHANGELOG.md` sekcję ze scalonych PR-ów od
   ostatniego tagu i otwiera PR „Wydanie X.Y.Z” z gałęzi `chore/wydanie-X.Y.Z`.
2. W tym PR popraw changelog, jeśli trzeba, i dodaj `docs/opisy-play/X.Y.Z.md` (opis dla graczy,
   [zasady](opisy-play/README.md)).
3. **Merge PR-a do `main`** (tylko właściciel). Workflow **Tag wydania** tworzy tag `vX.Y.Z` i uruchamia
   **Wydanie**.
4. **Wydanie**: testy (`ci.yml`), GitHub Release z opisem z changelogu, podpisany AAB
   i wgranie go na test wewnętrzny. Testerzy dostają aktualizację ze sklepu po kilku minutach
   (przy `PLAY_RELEASE_STATUS` = `draft` dopiero po opublikowaniu szkicu w Play Console).
5. Dalej ręcznie w Play Console: promocja na test zamknięty, a później na produkcję. Konto usługi
   z CI nie ma do tego uprawnień.

Lokalnie zamiast kroku 1: `python tools/version.py bump minor`, commit, PR. Tag ręczny (`git tag vX.Y.Z`
i push) też uruchamia Wydanie.

**Debug APK na żądanie:** Actions → Debug APK → Run workflow na dowolnej gałęzi uruchamia testy, buduje APK
(artefakt) i wysyła go na Dysk. Wydanie go nie buduje. Z terminala:

```powershell
gh workflow run debug-apk.yml --ref main
```

**AAB bez wydania:** Actions → Wydanie → Run workflow na dowolnej gałęzi buduje AAB jako artefakt. Do Google Play
trafia tylko AAB z tagu, a Google Play przyjmie każdy versionCode tylko raz.

**Lokalnie:**

```powershell
cd client; flutter build apk --debug --dart-define=NAKAMA_HOST=192.168.1.10
```

```powershell
cd client; flutter build appbundle --release
```

AAB podpisze się kluczem wysyłania z `client/android/key.properties` (poza gitem), a bez tego pliku
kluczem debug, którego Google Play nie przyjmie.

## Wymuszona aktualizacja

Aplikacja ze sklepu blokuje grę, gdy Google Play ma dla gracza nowszą wersję na jego ścieżce
([ADR 0021](adr/0021-wymuszona-aktualizacja.md)). W wydaniu nic się nie ustawia: gracz z produkcji zobaczy blokadę
dopiero po promocji wersji na produkcję.

- Działa od pierwszego wydania z tym kodem. Wersja 0.1.0 go nie ma, więc testerzy aktualizują ją ręcznie w sklepie.
- Działa tylko w aplikacji zainstalowanej z Google Play. Debug APK i AAB zainstalowany ręcznie nie są blokowane.

Sprawdzenie na teście wewnętrznym (potrzebne dwa kolejne wydania z tym kodem):

1. Wyłącz w Sklepie Play automatyczne aktualizacje gry i zainstaluj z niego starsze z dwóch wydań.
2. Opublikuj nowsze i poczekaj, aż strona gry w Sklepie Play pokaże „Aktualizuj”. Sklep odświeża to z opóźnieniem.
3. Otwórz grę: ma się pokazać pełnoekranowa aktualizacja Google. Anuluj ją: zostaje „Update required”, cofnięcie
   nie wraca do gry, a „Update” otwiera aktualizację znowu.
4. Zaktualizuj i sprawdź, że gra startuje bez blokady.
5. Przy kolejnym wydaniu wróć do gry z tła w trakcie treningu: blokada ma się pokazać dopiero w menu.

## Raporty awarii

Wersja release wysyła je do projektu Firebase z `client/android/app/google-services.json`, za zgodą gracza
([ADR 0027](adr/0027-raporty-awarii-i-statystyki.md)). Plik nie jest sekretem i leży w repozytorium, bez niego
Android się nie zbuduje. Budowa release wysyła do Firebase także mapę nazw R8, więc potrzebuje internetu.

## Jednorazowa konfiguracja

Robi ją właściciel. Nic z tego nie trafia do repozytorium.

### 1. Klucz wysyłania (upload key)

```powershell
powershell -ExecutionPolicy Bypass -File tools/upload_key.ps1
```

Skrypt pyta o hasło, tworzy `%USERPROFILE%\psf-klucze\psf-upload.jks` i zapisuje w GitHubie trzy sekrety
`ANDROID_UPLOAD_*` (wymaga `gh auth login`). Plik i hasło trzymaj poza repo (menedżer haseł plus kopia zapasowa). Przy Play App Signing Google podpisuje
aplikację własnym kluczem, a zgubiony klucz wysyłania resetujesz w Play Console.

Do lokalnych buildów `client/android/key.properties`:

```properties
storeFile=C:/sciezka/do/psf-upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

### 2. Aplikacja w Play Console

1. Utwórz aplikację „Paper Square Fighters”, gra, bezpłatna.
2. Pierwszy AAB wgraj ręcznie na test wewnętrzny (API nie przyjmie pakietu, dopóki aplikacja nie ma
   żadnej wersji). AAB weź z artefaktu workflow Wydanie uruchomionego ręcznie albo zbuduj lokalnie.
   Przy tym kroku włącz Play App Signing.
3. Test wewnętrzny → Testerzy: utwórz listę e-maili (do 100 osób) i wyślij im link do dołączenia.

Identyfikator `com.papersquare.paper_square_fighters` po pierwszym wgraniu jest trwały.

### 3. Konto usługi dla CI

Logowanie bez klucza, przez tę samą pulę `github` co wysyłka na Dysk (sekcja 6), ale tylko z przebiegów z tagu.

1. Google Cloud, projekt `paper-square-fighters`: włącz **Google Play Android Developer API** i utwórz konto usługi
   `psf-play` bez ról i kluczy.
2. Pula `github` → dostawca `paper-square-fighters`: dodaj mapowanie `attribute.tag_run` =
   `assertion.repository_id + ":" + assertion.ref_type`.
3. Pula `github` → Przyznaj dostęp → konto `psf-play`, atrybut `tag_run`, wartość `1503673289:tag`.
4. Play Console → Użytkownicy i uprawnienia → zaproś `psf-play@paper-square-fighters.iam.gserviceaccount.com`, tylko
   dla tej aplikacji, z uprawnieniem „Publikuj w ścieżkach testowych” (bez produkcji).

Dopóki aplikacja jest w Play Console wersją roboczą, ustaw `PLAY_RELEASE_STATUS` = `draft`: pipeline tworzy szkic
wersji, a publikujesz go w Play Console. Potem usuń zmienną, a wersje będą publikowane od razu.

### 4. GitHub (Settings repozytorium)

| Gdzie | Nazwa | Wartość |
|---|---|---|
| Secrets → Actions | `ANDROID_DEBUG_KEYSTORE_BASE64` | `%USERPROFILE%\.android\debug.keystore` w Base64; bez niego każdy debug APK ma inny klucz, nie aktualizuje poprzedniego i nie loguje przez Google |
| Secrets → Actions | `ANDROID_UPLOAD_KEYSTORE_BASE64` | klucz wysyłania w Base64 (ustawia `tools/upload_key.ps1`, tak jak dwa kolejne) |
| Secrets → Actions | `ANDROID_UPLOAD_KEY_ALIAS` | `upload` |
| Secrets → Actions | `ANDROID_UPLOAD_KEY_PASSWORD` | hasło klucza |
| Secrets → Actions | `ANDROID_UPLOAD_STORE_PASSWORD` | hasło magazynu (puste = to samo co klucza) |
| Variables → Actions | `PLAY_SERVICE_ACCOUNT` | `psf-play@paper-square-fighters.iam.gserviceaccount.com` (sekcja 3); bez niej wgranie do Google Play jest pomijane |
| Variables → Actions | `PLAY_RELEASE_STATUS` | `draft` albo brak (= `completed`) |
| Variables → Actions | `NAKAMA_HOST_TEST` | adres serwera testowego dla debug APK (opcjonalnie) |
| Variables → Actions | `NAKAMA_HOST` | adres serwera dla wersji ze sklepu (opcjonalnie) |
| Secrets → Actions | `NAKAMA_SERVER_KEY_TEST` | `SERVER_KEY` z `.env` serwera testowego (wymagany z `NAKAMA_HOST_TEST`) |
| Secrets → Actions | `NAKAMA_SERVER_KEY` | `SERVER_KEY` z `.env` serwera produkcyjnego (wymagany z `NAKAMA_HOST`) |
| Variables → Actions | `DRIVE_APK_FILE_ID`, `DRIVE_SERVICE_ACCOUNT`, `GOOGLE_WORKLOAD_IDENTITY_PROVIDER` | wysyłka debug APK na Dysk (sekcja 6); bez `DRIVE_APK_FILE_ID` jest pomijana |
| Actions → General | Allow GitHub Actions to create pull requests | włączone (PR „Wydanie X.Y.Z”) |

Bez sekretów klucza job AAB kończy się ostrzeżeniem i nic nie wgrywa.

### 5. Logowanie Google

Projekt Google Cloud `paper-square-fighters`, klienci OAuth: `PSF server` (Web), `PSF debug` (Android, SHA-1 klucza
debug) oraz `PSF sklep`, `PSF sklep PQC` i `PSF sklep poprzedni` (Android, po jednym na klucz z Play Console →
Podpisywanie aplikacji). Gdy klucz sklepu się zmieni, utwórz klienta z nowym SHA-1 i dopisz go do `prod`
w `deploy/deploy.sh`.
Zły SHA-1 albo pakiet wygląda w aplikacji jak rezygnacja gracza: okno Google znika bez komunikatu.

### 6. Debug APK na Dysku Google

Workflow Debug APK podmienia plik `psf-debug.apk` w folderze `debug_apk`; wersja i commit są w opisie pliku.
Poprzednie wersje Dysk usuwa sam, zwykle po 30 dniach. Konto usługi
nie ma miejsca na Dysku, więc plik musi należeć do właściciela, a konto być jego edytorem. Klucza nie ma: Google
przyjmuje tylko tokeny GitHuba z tego repozytorium. W Cloud Shell, w projekcie `paper-square-fighters`:

```bash
P=paper-square-fighters; N=$(gcloud projects describe $P --format='value(projectNumber)')
gcloud services enable drive.googleapis.com iamcredentials.googleapis.com sts.googleapis.com --project $P
gcloud iam service-accounts create psf-drive --display-name "Debug APK na Dysk" --project $P
gcloud iam workload-identity-pools create github --location global --project $P
gcloud iam workload-identity-pools providers create-oidc paper-square-fighters --location global \
  --workload-identity-pool github --issuer-uri https://token.actions.githubusercontent.com \
  --attribute-mapping "google.subject=assertion.sub,attribute.repository_id=assertion.repository_id" \
  --attribute-condition "assertion.repository_id == '1503673289'" --project $P
gcloud iam service-accounts add-iam-policy-binding psf-drive@$P.iam.gserviceaccount.com \
  --role roles/iam.workloadIdentityUser --project $P \
  --member "principalSet://iam.googleapis.com/projects/$N/locations/global/workloadIdentityPools/github/attribute.repository_id/1503673289"
echo "projects/$N/locations/global/workloadIdentityPools/github/providers/paper-square-fighters"
```

Ostatnia linia to `GOOGLE_WORKLOAD_IDENTITY_PROVIDER`, a `DRIVE_SERVICE_ACCOUNT` to
`psf-drive@paper-square-fighters.iam.gserviceaccount.com`. Udostępnij temu adresowi sam plik (edytor), nie folder.

## Czego jeszcze brakuje przed testami z ludźmi spoza domu

- Zmienne i sekrety serwerów w GitHubie (tabela wyżej). Serwery już działają: [deploy/README.md](../deploy/README.md).
- Zmienne `NAKAMA_HOST` = `api.paperfighters.com` i `NAKAMA_HOST_TEST` = `test.paperfighters.com`, gdy Caddy
  obsługuje już nowe adresy ([deploy/README.md](../deploy/README.md)).
- Przed produkcją w Play Console: ocena treści (IARC), zatwierdzenie strony w sklepie i wybór krajów. Teksty
  i grafiki sklepu: [docs/sklep](sklep/opis.md), grafiki tworzy `node docs/sklep/render.mjs`.
- W Google Cloud aplikacja OAuth jest w stanie „Testowanie”: do jej publikacji „Connect Google” działa tylko
  kontom testowym.
