# Paper Square Fighters

Mobilna gra 1v1 na iOS i Androida. Kartka w kratkę, dwóch graczy, jeden przycisk. Kratki same rosną w stronę przeciwnika, a w kluczowych momentach każdy gracz oddaje **jeden precyzyjny tap**. Kto trafi lepiej, ten wypycha front i zalewa bazę rywala. Mecz trwa 30–40 sekund.

Bez ulepszeń, bez power-upów, bez pay-to-win. Liczy się tylko wyczucie chwili.

Ciągłe tapowanie (kto szybciej tapie, ten wygrywa) zostanie później dodane jako alternatywny tryb **Szał**.

## Jak to wygląda

```
┌───────────────────┐
│ · · · · B · · · · │  ← baza gracza B (góra)
│ · · · · ▒ · · · · │
│ · · · · · · · · · │
│ · · · · · · · · · │
│ · · · · █ · · · · │
│ · · · █ █ █ · · · │
│ · · · · A · · · · │  ← baza gracza A (dół)
│              (◯TAP)│ ← okrąg zaciska się na przycisku: tapnij w punkt
└───────────────────┘
```

Odliczanie 3, 2, 1, START! Teren obu graczy rośnie sam. Co kilka sekund przychodzi **Moment**: wokół przycisku zaciska się okrąg i trzeba tapnąć dokładnie wtedy, gdy dotknie przycisku. Lepsze trafienie (PERFEKT, DOBRZE, OK) wygrywa Moment i zamalowuje kilka kratek naraz. Gdy twoje kratki otoczą bazę przeciwnika, wygrywasz przez nokaut.

## Dokumentacja

| Dokument | Zawartość |
|---|---|
| [01 Koncepcja i zasady](docs/01-koncepcja.md) | Tryb Moment (v1) i Szał (później), plansza, ocena tapu, warunki zwycięstwa |
| [02 Architektura](docs/02-architektura.md) | Flutter + Nakama, mecz liczony na serwerze, synchronizacja zegara, antycheat, ranking, wyzwania |
| [03 Monetyzacja](docs/03-monetyzacja.md) | Kosmetyki, edytor kolorów, awatary, jakie reklamy i gdzie, ceny |
| [04 Roadmapa](docs/04-roadmapa.md) | Etapy od prototypu do wydania w sklepach |
| [05 Konkurencja](docs/05-konkurencja.md) | Podobne gry i czym się różnimy |

## Struktura repozytorium

```
client/   aplikacja Flutter (iOS, Android)
server/   moduł gry dla Nakamy (TypeScript): logika meczu, ranking
docs/     dokumentacja projektowa
docker-compose.yml   lokalny serwer Nakama + PostgreSQL
```

## Szybki start (serwer lokalnie)

```bash
cd server && npm install && npm run build
cd .. && docker compose up
# konsola Nakamy: http://localhost:7351 (admin / password)
```

## Szybki start (klient)

```bash
cd client
flutter create . --platforms=ios,android --project-name paper_square_fighters
flutter pub get
flutter run
```

`flutter create .` dogenerowuje katalogi `ios/` i `android/`, których nie trzymamy w repo na etapie szkieletu.

## Status

Etap 0: dokumentacja i szkielet. Następny krok to grywalny prototyp (patrz [roadmapa](docs/04-roadmapa.md)).
