# ADR 0036: Pakiety stylistyczne i ich ceny

- **Status:** przyjęty
- **Data:** 2026-12-28
- **Issue:** #34, #38

## Kontekst

Sklep ma płatne awatary, emotki, kartki, style rysowania i motywy z podpisem „Coming soon”
([ADR 0022](0022-sklep-z-kosmetykami.md), [ADR 0023](0023-plansze-i-style-rysowania.md),
[ADR 0025](0025-motywy-gry.md)). ADR 0022 ustalił sprzedaż w zestawach raz na zawsze, bez waluty w grze, a ceny zostawił
na później. Drogę zakupu daje już „Bez reklam” ([ADR 0033](0033-zakup-bez-reklam.md)).

## Decyzja

| Produkt w Google Play | Zawartość | Cena |
|---|---|---|
| `style_emotes` | 6 emotek | 2,99 zł |
| `style_avatars` | 14 awatarów | 6,99 zł |
| `style_boards` | 9 kartek | 7,99 zł |
| `theme_chalkboard`, `theme_wood`, `theme_brick` | jeden motyw | po 9,99 zł |
| `style_pens` | 6 stylów rysowania | 14,99 zł |
| `style_themes` | 3 motywy: Chalkboard, Wood i Brick wall | 19,99 zł |

- **Zakup jednorazowy, na zawsze.** Zasady z ADR 0033 obowiązują bez zmian: potwierdza go serwer, należy do konta Google
  Play, korzysta z niego jeden profil naraz, a przenosi go „Restore purchases”.
- **Zwrot pieniędzy** zabiera pakiet. Wybrane z niego rzeczy wracają do darmowych. To, co gracz miał wcześniej albo ma
  z innego pakietu, zostaje.
- **Zestaw 3 motywów** gra proponuje tylko graczowi, który nie ma jeszcze żadnego z nich, żeby nikt nie płacił dwa razy.
- **Awatary i emotki do motywów** z ADR 0025 powstaną później. Kto kupił motyw wcześniej, dostanie je bez dopłaty.
- **Pojedynczych rzeczy** nie sprzedajemy.
- **Wyjątek od progu D1 > 35%:** pakiety włączamy przy pierwszym wydaniu, tak jak „Bez reklam”.
- **Cenę pokazuje Google Play**, gra nie ma jej w kodzie. Dopóki serwer nie ma kluczy Google, sklep pokazuje „Coming soon”.

## Rozważane opcje

- **Emotki za 4,99 zł i awatary za 7,99 zł** (odrzucone): właściciel obniżył ceny do 2,99 zł i 6,99 zł.
- **Czekanie ze sprzedażą motywów na ich awatary i emotki** (odrzucona): motywy są gotowe, a kupujący nic nie traci.
- **Pakiet ze wszystkim** (odłożona): trudniej wyjaśnić cenę komuś, kto ma już część rzeczy.

## Konsekwencje

- Posiadanie z zakupu wynika z zapisanych zakupów, a nie z dopisanych na stałe rzeczy. Dzięki temu zwrot i przeniesienie
  działają same, a przyszłe rzeczy do motywów dostaną wszyscy kupujący.
- W Google Play powstaje 8 produktów. Ich identyfikatorów nie da się potem zmienić.
- Regulamin musi opisać pakiety przed włączeniem.
- Kosmetyki nadal nie wpływają na mecz.

## Dotknięte dokumenty

- `docs/03-monetyzacja.md`: ceny i kolejność wdrażania.
- `docs/04-roadmapa.md`: etapy 5 i 6.
- `docs/adr/0022-sklep-z-kosmetykami.md`, `docs/adr/0025-motywy-gry.md`: status.
