# ADR 0004: Płatności: zakupy w sklepach z walidacją w Nakamie i reklamy AdMob z weryfikacją na serwerze

- **Status:** przyjęty, uzupełniony przez [ADR 0033](0033-zakup-bez-reklam.md) (pierwszy zakup, przenoszenie między profilami)
- **Data:** 2026-12-20
- **Issue:** brak

## Kontekst

Kosmetyki to dobra cyfrowe (`docs/03-monetyzacja.md`), więc sklepy aplikacji wymagają, by płacić przez
Google Play Billing i Apple In-App Purchase. Zasada uczciwości (`CLAUDE.md`) wymaga, by zakupy nie dawały
przewagi, a serwer był jedynym źródłem prawdy. Klient nie może sam sobie czegoś przyznać.

## Decyzja

**Zakupy**

1. Klient kupuje przez oficjalny pakiet `in_app_purchase`.
2. Klient wysyła paragon do Nakamy. Nakama waliduje go (`validatePurchaseGoogle` albo `validatePurchaseApple`).
3. Uprawnienie (kosmetyk) zapisuje serwer w storage, do którego zapis ma tylko serwer.
4. Konfiguracja Nakamy:
   - `iap.google.client_email` i `iap.google.private_key`: konto serwisowe z dostępem w Play Console,
   - `iap.apple.shared_password`.
5. Powiadomienia czasu rzeczywistego od Google i serwerowe od Apple obsługują zwroty: cofają kosmetyk.

**Reklamy**

6. Google AdMob przez `google_mobile_ads`.
7. Zgoda: formularz Google UMP (UE) i ATT na iOS.
8. Reklamy nagradzane z weryfikacją po stronie serwera (SSV): Google wywołuje endpoint Nakamy,
   serwer sprawdza podpis i dopiero wtedy przyznaje nagrodę.
9. Plik `app-ads.txt` na domenie strony gry. Ta sama strona hostuje politykę prywatności i stronę usuwania konta.

**Konta sklepowe**

10. Profil płatności w Google Play i umowa Paid Apps w App Store. Zapis do obu małych programów (stawka 15%).

## Rozważane opcje

- **`in_app_purchase` + walidacja w Nakamie** (wybrana): serwer zostaje źródłem prawdy, bez dodatkowego dostawcy,
  zgodnie z `docs/02-architektura.md`.
- **RevenueCat** (odrzucona na razie): kolejny dostawca i prowizja powyżej progu przychodu. Jego webhook
  i tak musiałby przyznawać rzeczy w Nakamie. Wrócić, gdy kod sklepów się rozrośnie.
- **Stripe i płatności www** (odrzucona): niedozwolone dla cyfrowych dóbr w aplikacji.

## Konsekwencje

- Monetyzacja nadal włączana wg kolejności z `docs/03-monetyzacja.md` (po becie, D1 > 35%).
- Nowe zależności (`in_app_purchase`, `google_mobile_ads`) wymagają zgody właściciela.
- Przyznawanie nagród i uprawnień robi wyłącznie serwer, tak jak ranking. Ma to przejść `security-review`.
- Dane płatnicze nie trafiają do gry ani do bazy (ADR 0002).

## Dotknięte dokumenty

- `docs/02-architektura.md`: wiersz Zakupy z uprawnieniami po stronie serwera.
- `docs/03-monetyzacja.md`: SSV i `app-ads.txt` w sekcji reklam nagradzanych; walidacja zakupów w sekcji kosmetyków.
