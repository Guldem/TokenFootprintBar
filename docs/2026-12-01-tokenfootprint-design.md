# TokenFootprint — ontwerp

Werktitel. Datum: 2026-12-01.

Markering: **[besloten]** = door Job gekozen in het gesprek. **[voorstel]** = keuze van Claude, nog niet door Job bevestigd.

## Waarom

Job wil zich bewuster worden van de milieu-impact van zijn eigen AI-gebruik, en de app uitdelen aan collega's die dat ook willen. [besloten] Het is een persoonlijk hulpmiddel, geen rapportage- of teamtool.

Inspiratie: [PokeTokenBar](https://github.com/chattymin/PokeTokenBar), een macOS-menubalk-app die lokale AI-logs leest en tokens telt. Wij vervangen de Pokémon-laag door een schatting van energie, CO2 en water.

## Doelen

- In de menubalk altijd één getal zien (standaard CO2 van vandaag). [voorstel]
- Bij een klik: energie, CO2 en water voor vandaag / week / maand, elk met een bandbreedte laag–midden–hoog, plus tastbare vergelijkingen en een verloop over 7 dagen.
- De waardes achter de aannames zijn makkelijk te tweaken via een config-bestand. [besloten]
- De app voelt native op macOS. [besloten]
- Collega's kunnen de app zonder ontwikkelomgeving installeren.

## Geen doel (nu)

- Cijfers van collega's onderling zien of vergelijken; geen server, geen accounts.
- Export of rapportage.
- Andere tools dan Claude Code en OpenCode/OpenChamber (dus geen Codex, Cursor, Gemini CLI …). Een volgende bron past in dezelfde interface.
- Native uiterlijk op Windows en Linux. Die krijgen een eenvoudig Material-scherm.
- Training van modellen en productie van hardware meerekenen. De app vermeldt dat dit er niet in zit.
- Ondertekenen/notariseren via een Apple Developer-account.

## Wat het nooit mag worden

- **Schijnprecisie**: nooit één getal zonder bandbreedte in het detailscherm; overal staat "schatting".
- **Zelf een verbruiker**: geen continu zwaar pollen; de app moet in rust vrijwel niets doen.
- **Data naar buiten**: de app doet geen enkele netwerkaanroep.

## Randvoorwaarden

- Flutter desktop (stable, 3.50 staat lokaal via FVM). [besloten: Flutter]
- macOS 14+ is het hoofdplatform; de meeste collega's werken op macOS. [besloten]
- Bouwen en testen gebeurt alleen op macOS. Voor Windows en Linux geldt "niet in de weg zitten": alleen pakketten die alle drie de platforms ondersteunen, en het Material-scherm wordt echt gebouwd. Of het daar compileert en werkt wordt nu niet gecontroleerd; er komt geen CI. [voorstel]
- De macOS-app draait zonder App Sandbox, anders kan hij `~/.claude` niet lezen. Daardoor is de Mac App Store geen optie.

## Aanpakken

| | Aanpak | Afweging |
|---|---|---|
| A | Per platform een eigen UI-laag (`macos_ui`, `fluent_ui`, Yaru) | Overal native; drie schermen bouwen waarvan twee niet te testen |
| B | Cupertino op Mac, Material elders | Minste werk; voelt op Mac als een iPhone-app |
| **C** | `macos_ui` op Mac, logica strikt gescheiden van UI, eenvoudig Material-scherm op Windows/Linux | Mac meteen goed; later doorgroeien naar A kost alleen een extra UI-laag |

**Gekozen: C** [besloten], omdat de meeste collega's op macOS werken.

## Ontwerp

### Opbouw

Drie lagen, waarvan alleen de bovenste platform-specifiek is:

1. **Bronnen** (`UsageSource`): leest logs en levert tokenregels `{tijdstip, model, input, output, cache_write, cache_read}`.
2. **Rekenlaag**: puur Dart, geen Flutter-afhankelijkheid. Tokens + config → energie, CO2, water in drie scenario's.
3. **UI**: tray-icoon + popover. `macos_ui` op macOS, Material elders.

### Bron: Claude Code

- Leest `~/.claude/projects/**/*.jsonl` (op Windows `%USERPROFILE%\.claude\projects`).
- Telt alleen regels met `type: "assistant"` en een `message.usage`. Gebruikt `message.model`, `timestamp` en uit `usage`: `input_tokens`, `output_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`.
- Dedupliceert op `message.id` (dezelfde boodschap komt meerdere keren voor in de logs).
- Incrementeel: per bestand wordt de gelezen byte-positie onthouden; alleen nieuwe regels worden verwerkt.
- Verversen: bij openen van de popover, en verder elke 60 seconden een goedkope controle op gewijzigde bestanden. [voorstel]
- Onleesbare regels worden overgeslagen, nooit een crash.

### Bron: OpenCode en OpenChamber [besloten: meenemen]

OpenChamber is een schil om OpenCode: het start een eigen OpenCode-server en heeft geen eigen gebruiksdatabase. Op Jobs machine komt al het gebruik van beide in dezelfde database terecht, dus één lezer dekt beide. De app kan ze daardoor niet van elkaar onderscheiden en toont ze samen als "OpenCode".

- Leest `~/.local/share/opencode/opencode.db` (SQLite), strikt alleen-lezen. De database is groot (2,7 GB bij Job) en wordt tijdens gebruik beschreven; de app mag hem nooit blokkeren of wijzigen.
- Tabel `message`, kolom `data` (JSON). Telt alleen `role: "assistant"`. Gebruikt `modelID`, `providerID`, `time.created` en `tokens`: `input`, `output`, `reasoning`, `cache.read`, `cache.write`.
- `reasoning` telt mee als output-tokens. [voorstel]
- Berichten worden tijdens het genereren bijgewerkt: de app houdt per `message.id` de laatste stand bij en haalt alleen rijen op met een nieuwere `time_updated` dan de vorige keer.
- De eerste keer worden alle berichten gelezen (bij Job ca. 35.000 rijen; dat duurt enkele seconden) en gebeurt buiten de UI-thread.
- Ontbreekt de database, dan is de bron simpelweg leeg.

Gevolg voor de config: via OpenCode gebruikt Job ook Gemini- en GPT-modellen (via GitHub Copilot), en modelnamen wijken af van die in Claude Code (`claude-opus-4.6` tegenover `claude-opus-4-6`). De config krijgt dus ook regels voor Gemini- en GPT-families en de patronen moeten beide schrijfwijzen dekken.

### Opslag

De app bewaart **tokens per dag per bron per model**, niet de uitgerekende impact. Zo rekent een aangepaste config ook de hele historie opnieuw door. Opslag is één JSON-bestand in de app-data-map, met daarnaast de leespositie per logbestand en de al getelde `message.id`'s voor de deduplicatie. [voorstel]

Week en maand zijn kalenderperiodes in lokale tijd (week begint op maandag). [voorstel]

### Rekenlaag

Per scenario (laag / midden / hoog):

```
energie_Wh = Σ per model, per tokensoort:  tokens / 1000 × Wh_per_1k[model][soort]
energie_totaal = energie_Wh × PUE
CO2_g   = energie_totaal_kWh × stroomnet_gCO2_per_kWh
water_L = energie_kWh (zonder PUE) × water_koeling_L_per_kWh
        + energie_totaal_kWh × water_stroomopwekking_L_per_kWh
```

Modellen worden gematcht op patroon (bijv. `claude-opus-*`), met een `default` voor onbekende modellen. Onbekende modellen worden in het aannames-scherm genoemd.

### Config-bestand

- Formaat: **YAML**, omdat er commentaar met bronvermelding bij elke waarde kan staan. [voorstel]
- De app levert een standaardbestand mee. Bij de eerste start wordt dat gekopieerd naar een vaste plek voor de gebruiker (macOS: `~/Library/Application Support/TokenFootprint/factors.yaml`).
- In de popover opent "Aannames…" een scherm met de huidige waardes (alleen-lezen) en een knop "Open config-bestand" die het in de standaard-editor opent. Bewerken gebeurt in het bestand, niet in de app. [voorstel]
- De app laadt het bestand opnieuw zodra het wijzigt. Bij een fout in het bestand blijven de laatste geldige waardes actief en toont de app een melding met de regel waar het misgaat.
- Collega's kunnen een aangepast bestand simpelweg aan elkaar doorgeven.

Schets van de inhoud:

```yaml
version: 1
scenarios: [low, mid, high]

models:
  - match: "claude-opus-*"
    wh_per_1k_tokens:          # bron: …
      input:       { low: …, mid: …, high: … }
      output:      { low: …, mid: …, high: … }
      cache_write: { low: …, mid: …, high: … }
      cache_read:  { low: …, mid: …, high: … }
  - match: "default"
    wh_per_1k_tokens: { … }

datacenter:
  pue:                        { low: …, mid: …, high: … }
  water_cooling_l_per_kwh:    { low: …, mid: …, high: … }

grid:
  co2_g_per_kwh:              { low: …, mid: …, high: … }
  water_l_per_kwh:            { low: …, mid: …, high: … }

equivalents:
  car_co2_g_per_km: …
  glass_of_water_l: 0.2
  kettle_boil_wh: …
```

### Scherm

```
┌──────────────────────────────────┐
│  Vandaag   Week   Maand          │
│                                  │
│  ⚡ 0,42 kWh      (0,15 – 1,1)   │
│  ☁️ 118 g CO2     (40 – 310)     │
│  💧 0,9 L water   (0,3 – 2,4)    │
│                                  │
│  ≈ 0,7 km autorijden             │
│  ≈ 4 glazen water                │
│                                  │
│  ▁▂▅▃▇▂▁  afgelopen 7 dagen      │
│                                  │
│  Claude Code 62% · OpenCode 38%  │
│                                  │
│  Aannames…            Afsluiten  │
└──────────────────────────────────┘
```

- De verdeling per tool is het aandeel in de CO2 van de gekozen periode. [voorstel]

- Het grote getal is scenario "midden", de bandbreedte staat erachter.
- Eenheden schalen mee (Wh/kWh, g/kg, mL/L).
- Het menubalk-getal is instelbaar: CO2, energie of water van vandaag. [voorstel]
- Geen Dock-icoon op macOS; de app leeft alleen in de menubalk.
- Start bij inloggen is aan te zetten. [voorstel]
- Taal: Nederlands en Engels, volgt het systeem. [voorstel]
- Licht en donker volgen het systeem.

### Uitdelen aan collega's

Een script bouwt een release-`.app` en zipt die. De app is niet genotariseerd, dus collega's moeten hem de eerste keer vrijgeven via Systeeminstellingen → Privacy en beveiliging → "Open toch" (of de quarantaine-vlag verwijderen met `xattr`). De README legt dit uit. [voorstel]

## Aan de bouwer

- **Standaardwaardes in de config**: deze moeten onderbouwd worden met openbare bronnen (onderzoek naar energie per token, PUE- en waterrapportages van datacenters, CO2-intensiteit van stroomnetten). Elke waarde krijgt een bronregel als commentaar. Waar geen bron per model bestaat, wordt geschaald op modelgrootte en wordt dat er eerlijk bij gezet. Job loopt de waardes daarna na.
- Keuze van pakketten voor tray, vensterpositie, bestandsbewaking en start-bij-inloggen.
- Precieze plaatsing van de popover onder het menubalk-icoon.
- Tests: unit-tests voor de parser (incl. dedup en kapotte regels), de rekenlaag en het laden/valideren van de config.

## Afwijkingen tijdens de bouw

- **Opslag**: SQLite in plaats van één JSON-bestand, met één rij per bericht. Daarmee tellen herhaalde logregels en bijgewerkte berichten vanzelf één keer.
- **Config**: per model alleen de energie per 1.000 output-tokens, plus één gedeelde set gewichten (`token_weights`) voor input, cache-write en cache-read. Geen bron geeft die verhoudingen per model, en zo is het bestand korter en makkelijker te tweaken.
- **OpenCode**: nieuwere versies bewaren berichten in de tabel `session_message` in plaats van `message`. De lezer leest beide; gemigreerde berichten hebben in beide hetzelfde id en tellen één keer.
- **Pakketten**: `nativeapi` (tray, venster, start bij inloggen) in plaats van `tray_manager` en `window_manager`; de huidige versies daarvan zijn een dunne laag over `nativeapi`.
- **Leesrechten**: de app-sandbox staat uit, en de engine wordt bij het starten expliciet gestart omdat het venster verborgen begint.

## Toegevoegd na de eerste versie

- Het overzicht toont het aantal tokens in de periode, met input, output en cache (gelezen plus geschreven) apart.
- De vergelijkingen zijn ladders per grootheid in `equivalents` (`energy`, `co2`, `water`): de app toont de grootste stap die minstens één keer past. De oude losse waardes (`car_co2_g_per_km` en dergelijke) worden genegeerd; ontbreekt een ladder, dan gelden de ingebouwde.
- Het venster is 340×560 in plaats van 340×500.
