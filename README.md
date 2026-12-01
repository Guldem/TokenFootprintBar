# TokenFootprint

Een menubalk-app die schat hoeveel energie, CO₂ en water je AI-codeertools verbruiken. De app leest alleen lokale logbestanden en maakt geen netwerkverbinding.

Ondersteunde tools:

- **Claude Code**: `~/.claude/projects/**/*.jsonl`
- **OpenCode en OpenChamber**: `~/.local/share/opencode/opencode.db` (beide schrijven naar dezelfde database en zijn niet van elkaar te onderscheiden)

## Het zijn schattingen

Geen enkele aanbieder publiceert het energieverbruik per token. Alle waardes zijn afgeleid uit openbare bronnen en de onzekerheid is groot: tussen het lage en het hoge scenario zit al snel een factor 100 of meer. Lees het getal als een orde van grootte. Training van modellen en productie van hardware tellen niet mee.

## Installeren (macOS 14 of nieuwer)

1. Pak `TokenFootprint-macos.zip` uit en sleep `TokenFootprint.app` naar Programma's.
2. De app is niet door Apple genotariseerd. Open hem één keer, kies daarna in Systeeminstellingen → Privacy en beveiliging voor "Open toch". Of verwijder de quarantaine-vlag:

   ```bash
   xattr -dr com.apple.quarantine /Applications/TokenFootprint.app
   ```

3. Het blaadje verschijnt in de menubalk. Klik erop voor het overzicht; rechtsklik voor een menu met Stop.

## Aannames aanpassen

Alle aannames staan in één bestand met de bron bij elke waarde:

```
~/Library/Application Support/TokenFootprint/factors.yaml
```

Open het via Aannames… → Open config-bestand. Na opslaan rekent de app meteen alles opnieuw door, ook de historie. Bij een fout in het bestand blijven de laatste geldige waardes actief en meldt de app wat er mis is. Verwijder het bestand om bij de volgende start de standaardwaardes terug te krijgen.

De berekening per scenario (laag / midden / hoog):

```
gewogen tokens = output + input × w_input + cache_write × w_cache_write + cache_read × w_cache_read
IT-energie     = gewogen tokens / 1000 × Wh per 1.000 output-tokens van het model
energie        = IT-energie × PUE
CO₂            = energie × CO₂-intensiteit van het stroomnet
water          = IT-energie × koelwater per kWh + energie × water voor stroomopwekking per kWh
```

Het overzicht toont ook het aantal tokens in de periode (input, output en cache), zodat je ziet waar de schatting op rust.

De vergelijkingen ("≈ 3 emmers water") groeien mee met het verbruik: per grootheid staat onder `equivalents` een ladder van klein naar groot, en de app toont de grootste stap die minstens één keer past. Stappen toevoegen of aanpassen kan in hetzelfde bestand. Een config-bestand van vóór deze ladders blijft werken en krijgt de ingebouwde ladders.

Bij codeertools bestaat het grootste deel van de tokens uit cache-reads. `token_weights.cache_read` heeft daardoor de meeste invloed op de uitkomst, en juist die waarde is nergens gemeten.

## Ontwikkelen

Flutter 3.50 of nieuwer.

```bash
flutter test
```

```bash
flutter run -d macos
```

```bash
./tool/build_macos.sh
```

Het laatste commando maakt `dist/TokenFootprint-macos.zip` om uit te delen. Met `TOKENFOOTPRINT_SHOW=1` in de omgeving opent het venster vanzelf na het starten. `TOKENFOOTPRINT_SHOTS=<map> flutter test test/popover_test.dart` schrijft afbeeldingen van elk scherm weg.

Opbouw:

| Map | Inhoud |
|---|---|
| `lib/core` | Rekenlaag, config en opslag; puur Dart |
| `lib/sources` | Eén lezer per tool. Een nieuwe tool: implementeer `UsageSource` en voeg hem toe in `sync.dart` |
| `lib/ui` | Eén gedeelde opmaak (`popover.dart`) met per platform een set bedieningselementen (`Kit`) |
| `lib/app` | Controller, tray-icoon en venster |
| `assets/factors.yaml` | Standaardwaardes met bronnen |

De app bewaart per bericht de tokens in een eigen SQLite-bestand (`usage.sqlite` naast de config). De logs van de tools zelf worden alleen gelezen.

## Windows en Linux

De code is platformonafhankelijk opgezet en heeft een Material-scherm voor deze platforms, maar is daar nooit gebouwd of getest.

## Licentie

MIT, zie [LICENSE](LICENSE).
