# ADR 0016: Reklamy w czterech stałych miejscach, bez nagród

- **Status:** przyjęty
- **Data:** 2026-12-22
- **Issue:** brak

## Kontekst

Właściciel chce zwykłych reklam AdMob, tylko w miejscach, które sam wybrał, bez reklam wstawianych automatycznie.
`docs/03-monetyzacja.md` zakładał reklamy nagradzane i wykluczał banery („Banery: Nie”), między innymi przez
przypadkowe kliknięcia przy tapowaniu. Formularz zgody (#30), prawdziwe identyfikatory AdMob i polityka
prywatności jeszcze nie są gotowe, a każdy tag wgrywa AAB do Google Play.

## Decyzja

Reklamy są dokładnie w czterech miejscach i nie dają nagród. Są widoczne, ale nigdy nie blokują interfejsu:

1. **Menu:** baner 320×50 na dole, pod przewijaną treścią.
2. **Profil (wybór awatara):** taki sam baner na dole, ukryty przy otwartej klawiaturze.
3. **Po meczu:** baner pod kartką wyniku, co najmniej 24 dp od przycisków: 320×100, a na niskim ekranie (telefon
   poziomo) 320×50. „Menu” i „Next match” działają od razu. Baner jest po każdym meczu, bez limitów, bo niczego
   nie wstrzymuje.
4. **Szukanie rywala:** baner na dole, z dala od „Cancel”, tylko w fazie `lobby`.

Mecz turnieju ([ADR 0015](0015-turniej-w-grupie.md)) używa tych samych ekranów czekania i wyniku, więc ma te same
banery. Ekrany grup i drabinka reklam nie mają.

- **Przy szukaniu rywala tylko baner.** Mecz może znaleźć się w każdej chwili, a gracz ma 5 s na „Ready!”
  ([ADR 0006](0006-potwierdzenie-gotowosci-przed-meczem.md)). Reklama na środku zasłoniłaby kartkę gotowości.
- **Po meczu reklama pojawia się 1,5 s po wejściu kartki.** Kartka wchodzi 800 ms po końcu meczu, a gracz Szału może
  wtedy jeszcze stukać w TAP w tym samym miejscu. Do tego czasu miejsce jest puste, a reklama ładuje się w tle.
- **Ta decyzja uchyla regułę „Banery: Nie”** i argument o przypadkowych kliknięciach z `docs/03-monetyzacja.md`
  dla menu, profilu, szukania rywala i kartki wyniku: tam się nie tapuje na czas. **W meczu, na odliczaniu i na kartce
  gotowości banery są nadal zakazane.**
- **Na razie tylko build debug**, z testowymi identyfikatorami Google, dopóki nie ma prawdziwych identyfikatorów,
  formularza zgody (Google UMP, ATT na iOS) i polityki prywatności. Kod Dart prosi o reklamy tylko przy `kDebugMode`.
- **Na Androidzie release i profile nie uruchamiają SDK.** Sam `kDebugMode` nie wystarcza, bo SDK startuje z procesem,
  przed `main()`. Manifest release usuwa więc `MobileAdsInitProvider` i start WorkManagera, którego używa tylko SDK
  reklam. Biblioteka zostaje w paczce, ale nic jej nie uruchamia.
- **iOS jest niesprawdzony.** `Info.plist` jest wspólny dla wszystkich buildów i ma testowy identyfikator. Nie wiadomo,
  co SDK robi tam przy starcie. Trzeba to rozstrzygnąć przed pierwszym wydaniem na iOS.
- **Weryfikacja na serwerze (SSV) z [ADR 0004](0004-platnosci-sklepy-i-reklamy-ssv.md) nie jest tu potrzebna**, bo
  reklama niczego nie przyznaje. Dotyczy nadal reklam nagradzanych, jeśli powstaną.

### Aktualizacja 2026-12-22: prawdziwe reklamy na Androidzie

Zastępuje punkty o buildzie debug i o release bez SDK oraz konsekwencje, które z nich wynikają.

- **Release na Androidzie pokazuje prawdziwe reklamy**, a debug i profile testowe reklamy Google. Identyfikator
  aplikacji jest w `client/android/app/build.gradle.kts`, a banera w `client/lib/ads/game_ads.dart`. Oba są publiczne.
- Manifest release, który wycinał SDK, jest usunięty. Wracają uprawnienia SDK, w tym `AD_ID`, więc Play Console
  wymaga deklaracji reklam i identyfikatora reklamowego oraz aktualizacji Data safety.
- `client/android/app/proguard-rules.pro` chroni bazę WorkManagera przed R8, bo bez tego release pada przy starcie.
- `https://paperfighters.com/app-ads.txt` autoryzuje konto AdMob. Google Play musi mieć tę domenę jako stronę dewelopera.
- Bez opublikowanego formularza zgody dla tej aplikacji w AdMob gracz z UE nie zobaczy reklam.
- Telefony testerów trzeba dodać w AdMob jako urządzenia testowe, bo każdy tag trafia na test wewnętrzny.
- **iOS bez zmian:** reklamy tylko w debug.

### Aktualizacja 2026-12-29: aplikacja AdMob połączona z Google Play

- Release używa aplikacji AdMob `~1216956581` i jej jednostki banerowej `/7562873085`. Ta aplikacja jest połączona
  z wpisem gry w Google Play, a poprzednia (`~4667260783`) nie jest i miała ograniczone wyświetlanie reklam.
- Poprzedniej nie da się już połączyć, bo AdMob przypisuje wpis w sklepie tylko do jednej aplikacji. Zostaje w AdMob
  razem ze swoim formularzem zgody, dopóki gracze mają wersję 1.0.1 lub starszą.

## Rozważane opcje

- **Cztery stałe miejsca bez nagród** (wybrana): właściciel wie, gdzie i kiedy gracz widzi reklamę.
- **Reklamy automatyczne, także przy otwarciu aplikacji** (odrzucona): pojawiałyby się poza wybranymi miejscami.
- **Reklamy nagradzane** (odrzucone w tej zmianie): właściciel chce reklam bez nagród.
- **Reklamy pełnoekranowe** (odrzucone): decyzja właściciela, reklama ma być widoczna, ale nie może blokować ekranu.
- **Okno z reklamą po meczu** (odrzucone): z tego samego powodu; wymagałoby dodatkowego zamykania.

## Konsekwencje

- Nowa zależność `google_mobile_ads`. Kod reklam jest w `client/lib/ads/`.
- SDK bez identyfikatora aplikacji wywala grę przy starcie, więc testowy jest w `src/debug/AndroidManifest.xml`
  i w `Info.plist`.
- `client/android/app/src/release/AndroidManifest.xml` wycina start SDK i uprawnienia, które wnosi tylko ono, w tym
  `AD_ID`. Build profile używa tego samego pliku.
- W release zostają nieaktywne wpisy SDK: aktywności i usługa reklam, składniki WorkManagera, dwie flagi i `queries`.
- Bez tego manifestu release pada przy starcie: R8 psuje bazę WorkManagera
  ([googleads-mobile-flutter#1532](https://github.com/googleads/googleads-mobile-flutter/issues/1532), odtworzone na
  emulatorze).
- Gracz, który kliknie baner przy szukaniu rywala, wychodzi z gry i może przegapić „Ready!”.
- Debug APK trafia do testerów i łączy się z Google po reklamy testowe bez formularza zgody. Zapytania są
  oznaczone jako niespersonalizowane.
- Przed włączeniem w release: prawdziwe identyfikatory aplikacji i jednostek, zgoda (#30), `SKAdNetworkItems`
  w `Info.plist`, `app-ads.txt`, polityka prywatności, deklaracje Data safety, App Privacy i identyfikatora
  reklamowego, usunięcie manifestu release i warunku `kDebugMode`, a przed tym reguły R8 dla WorkManagera
  i uruchomienie release na urządzeniu.

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz o reklamach.
- `docs/03-monetyzacja.md`: tabela źródeł, ceny, sekcje o banerach i kartce wyniku, kolejność wdrażania.
- `docs/04-roadmapa.md`: miejsca na reklamy przed etapami 5 i 6.
- `README.md`: status.
