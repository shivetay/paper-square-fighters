# ADR 0014: Reklamy w czterech stałych miejscach, bez nagród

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

- **Przy szukaniu rywala tylko baner.** Mecz może znaleźć się w każdej chwili, a gracz ma 5 s na „Ready!”
  ([ADR 0006](0006-potwierdzenie-gotowosci-przed-meczem.md)). Reklama na środku zasłoniłaby kartkę gotowości.
- **Po meczu reklama pojawia się 1,5 s po wejściu kartki.** Kartka wchodzi 800 ms po końcu meczu, a gracz Szału może
  wtedy jeszcze stukać w TAP w tym samym miejscu. Do tego czasu miejsce jest puste, a reklama ładuje się w tle.
- **Ta decyzja uchyla regułę „Banery: Nie”** i argument o przypadkowych kliknięciach z `docs/03-monetyzacja.md`
  dla menu, profilu, szukania rywala i kartki wyniku: tam się nie tapuje na czas. **W meczu, na odliczaniu i na kartce
  gotowości banery są nadal zakazane.**
- **Na razie tylko build debug** na Androidzie i iOS, z testowymi identyfikatorami Google. Wersja release nie
  uruchamia SDK i nie prosi o reklamy, dopóki nie ma prawdziwych identyfikatorów, formularza zgody (Google UMP,
  ATT na iOS) i polityki prywatności.
- **Weryfikacja na serwerze (SSV) z [ADR 0004](0004-platnosci-sklepy-i-reklamy-ssv.md) nie jest tu potrzebna**, bo
  reklama niczego nie przyznaje. Dotyczy nadal reklam nagradzanych, jeśli powstaną.

## Rozważane opcje

- **Cztery stałe miejsca bez nagród** (wybrana): właściciel wie, gdzie i kiedy gracz widzi reklamę.
- **Reklamy automatyczne, także przy otwarciu aplikacji** (odrzucona): pojawiałyby się poza wybranymi miejscami.
- **Reklamy nagradzane** (odrzucone w tej zmianie): właściciel chce reklam bez nagród.
- **Reklamy pełnoekranowe** (odrzucone): decyzja właściciela, reklama ma być widoczna, ale nie może blokować ekranu.
- **Okno z reklamą po meczu** (odrzucone): z tego samego powodu; wymagałoby dodatkowego zamykania.

## Konsekwencje

- Nowa zależność `google_mobile_ads`. Kod reklam jest w `client/lib/ads/`.
- SDK bez identyfikatora aplikacji wywala grę przy starcie, więc w `AndroidManifest.xml` i `Info.plist` są testowe.
- Z wersji release usunięte są uprawnienia reklamowe dokładane przez SDK, w tym `AD_ID`
  (`client/android/app/src/release/AndroidManifest.xml`).
- Gracz, który kliknie baner przy szukaniu rywala, wychodzi z gry i może przegapić „Ready!”.
- Debug APK trafia do testerów i łączy się z Google po reklamy testowe bez formularza zgody. Zapytania są
  oznaczone jako niespersonalizowane.
- Przed włączeniem w release: prawdziwe identyfikatory aplikacji i jednostek,
  zgoda (#30), `SKAdNetworkItems` w `Info.plist`, `app-ads.txt`, polityka prywatności, deklaracje Data safety, App Privacy i identyfikatora
  reklamowego, usunięcie manifestu release i warunku `kDebugMode`.

## Dotknięte dokumenty

- `docs/03-monetyzacja.md`: tabela źródeł, ceny, sekcje o banerach i kartce wyniku, kolejność wdrażania.
- `docs/04-roadmapa.md`: miejsca na reklamy przed etapami 5 i 6.
- `README.md`: status.
