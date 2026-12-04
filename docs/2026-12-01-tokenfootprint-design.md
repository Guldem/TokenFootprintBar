# TokenFootprint — design

Date: 2026-12-01.

Markers: **[decided]** = chosen by the author in the design conversation. **[proposal]** = a choice made by Claude that the author did not explicitly confirm.

## Why

The author wants to become more aware of the environmental impact of their own AI usage, and to hand the app to colleagues who want the same. [decided] It is a personal tool, not a reporting or team tool.

Inspiration: [PokeTokenBar](https://github.com/chattymin/PokeTokenBar), a macOS menu bar app that reads local AI logs and counts tokens. This app replaces the Pokémon layer with an estimate of energy, CO₂ and water.

## Goals

- Always see one number in the menu bar (CO₂ of today by default). [proposal]
- On click: energy, CO₂ and water for today / week / month, each with a low–mid–high range, plus tangible comparisons and a 7-day trend.
- The values behind the assumptions are easy to tweak through a config file. [decided]
- The app feels native on macOS. [decided]
- Colleagues can install the app without a development environment.

## Non-goals (for now)

- Seeing or comparing each other's numbers; no server, no accounts.
- Export or reporting.
- Tools other than Claude Code and OpenCode/OpenChamber (so no Codex, Cursor, Gemini CLI …). A further source fits the same interface.
- A native look on Windows and Linux. Those get a simple Material screen.
- Counting model training and hardware manufacturing. The app states that these are not included.
- Signing or notarizing through an Apple Developer account.

## What it must never become

- **False precision**: never a single number without a range in the detail screen; "estimate" is stated everywhere.
- **A consumer itself**: no continuous heavy polling; at rest the app must do next to nothing.
- **Data leaving the machine**: the app makes no network calls at all.

## Constraints

- Flutter desktop (stable; 3.50 through FVM). [decided: Flutter]
- macOS 14+ is the main platform; most colleagues work on macOS. [decided]
- Building and testing happens on macOS only. For Windows and Linux the rule is "don't get in the way": only packages that support all three platforms, and the Material screen is really built. Whether it compiles and works there is not checked; there is no CI. [proposal]
- The macOS app runs without the App Sandbox, otherwise it cannot read `~/.claude`. That rules out the Mac App Store.

## Approaches

| | Approach | Trade-off |
|---|---|---|
| A | A separate UI layer per platform (`macos_ui`, `fluent_ui`, Yaru) | Native everywhere; three screens to build, two of which cannot be tested |
| B | Cupertino on Mac, Material elsewhere | Least work; feels like an iPhone app on a Mac |
| **C** | `macos_ui` on Mac, logic strictly separated from UI, a simple Material screen on Windows/Linux | Mac is right from the start; growing into A later only costs an extra UI layer |

**Chosen: C** [decided], because most colleagues work on macOS.

## Design

### Structure

Three layers, of which only the top one is platform specific:

1. **Sources** (`UsageSource`): read logs and deliver token records `{time, model, input, output, cache_write, cache_read}`.
2. **Calculation**: pure Dart, no Flutter dependency. Tokens + config → energy, CO₂ and water in three scenarios.
3. **UI**: tray icon + popover. `macos_ui` on macOS, Material elsewhere.

### Source: Claude Code

- Reads `~/.claude/projects/**/*.jsonl` (on Windows `%USERPROFILE%\.claude\projects`).
- Counts only lines with `type: "assistant"` and a `message.usage`. Uses `message.model`, `timestamp` and from `usage`: `input_tokens`, `output_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`.
- Deduplicates on `message.id` (the same message appears several times in the logs).
- Incremental: the byte position read so far is remembered per file; only new lines are processed.
- Refresh: when the popover opens, and otherwise a cheap check for changed files every 60 seconds. [proposal]
- Unreadable lines are skipped; never a crash.

### Source: OpenCode and OpenChamber [decided: include]

OpenChamber is a shell around OpenCode: it starts its own OpenCode server and has no usage database of its own. All usage of both ends up in the same database, so one reader covers both. The app cannot tell them apart and shows them together as "OpenCode". (This was concluded from OpenChamber having no database of its own, not proven by experiment.)

- Reads `~/.local/share/opencode/opencode.db` (SQLite), strictly read-only. The database can be large (several GB) and is written to during use; the app must never lock or change it.
- Table `message`, column `data` (JSON). Counts only `role: "assistant"`. Uses `modelID`, `providerID`, `time.created` and `tokens`: `input`, `output`, `reasoning`, `cache.read`, `cache.write`.
- `reasoning` counts as output tokens. [proposal]
- Messages are updated while they are generated: the app keeps the latest state per `message.id` and only fetches rows with a newer `time_updated` than last time.
- The first time, all messages are read (tens of thousands of rows; this takes a few seconds), off the UI thread.
- If the database is missing, the source is simply empty.

Consequence for the config: OpenCode is also used with Gemini and GPT models (through GitHub Copilot), and model names differ from those in Claude Code (`claude-opus-4.6` versus `claude-opus-4-6`). The config therefore also has entries for the Gemini and GPT families, and the patterns must cover both spellings.

### Storage

The app stores **tokens per day per source per model**, not the calculated impact. That way a changed config also recalculates all history. Storage is one JSON file in the app data folder, together with the read position per log file and the `message.id`s already counted for deduplication. [proposal; replaced during the build, see below]

Week and month are calendar periods in local time (the week starts on Monday). [proposal]

### Calculation

Per scenario (low / mid / high):

```
energy_Wh    = Σ per model, per token kind:  tokens / 1000 × Wh_per_1k[model][kind]
energy_total = energy_Wh × PUE
CO2_g        = energy_total_kWh × grid_gCO2_per_kWh
water_L      = energy_kWh (without PUE) × cooling_water_L_per_kWh
             + energy_total_kWh × water_for_electricity_L_per_kWh
```

Models are matched by pattern (e.g. `claude-opus-*`), with a `default` for unknown models. Unknown models are listed on the assumptions screen.

### Config file

- Format: **YAML**, because each value can carry a comment with its source. [proposal]
- The app ships a default file. On first start it is copied to a fixed place for the user (macOS: `~/Library/Application Support/TokenFootprint/factors.yaml`).
- In the popover, "Assumptions…" opens a screen with the current values (read-only) and a button "Open config file" that opens it in the default editor. Editing happens in the file, not in the app. [proposal]
- The app reloads the file as soon as it changes. If the file contains an error, the last valid values stay active and the app shows a message with the line where it goes wrong.
- Colleagues can simply pass a tweaked file to each other.

Sketch of the contents (the shape changed during the build, see below):

```yaml
version: 1
scenarios: [low, mid, high]

models:
  - match: "claude-opus-*"
    wh_per_1k_tokens:          # source: …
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

### Screen

```
┌──────────────────────────────────┐
│  Today   Week   Month            │
│                                  │
│  ⚡ 0.42 kWh      (0.15 – 1.1)   │
│  ☁️ 118 g CO2     (40 – 310)     │
│  💧 0.9 L water   (0.3 – 2.4)    │
│                                  │
│  ≈ 0.7 km by car                 │
│  ≈ 4 glasses of water            │
│                                  │
│  ▁▂▅▃▇▂▁  last 7 days            │
│                                  │
│  Claude Code 62% · OpenCode 38%  │
│                                  │
│  Assumptions…              Quit  │
└──────────────────────────────────┘
```

- The split per tool is the share in the CO₂ of the chosen period. [proposal]
- The large number is the mid scenario; the range follows it.
- Units scale along (Wh/kWh, g/kg, mL/L).
- The menu bar number is configurable: CO₂, energy or water of today. [proposal]
- No Dock icon on macOS; the app lives in the menu bar only.
- Launch at login can be switched on. [proposal]
- Language: Dutch and English, following the system. [proposal]
- Light and dark follow the system.

### Handing out to colleagues

A script builds a release `.app` and zips it. The app is not notarized, so colleagues have to allow it the first time through System Settings → Privacy & Security → "Open Anyway" (or remove the quarantine flag with `xattr`). The README explains this. [proposal]

## Left to the builder

- **Default values in the config**: these must be backed by public sources (research on energy per token, PUE and water reports of data centres, CO₂ intensity of grids). Each value gets a source line as a comment. Where no per-model source exists, values are scaled by model size and that is stated honestly. The author reviews the values afterwards.
- Choice of packages for tray, window position, file watching and launch at login.
- Exact placement of the popover under the menu bar icon.
- Tests: unit tests for the parser (including dedup and broken lines), the calculation and loading/validating the config.

## Deviations during the build

- **Storage**: SQLite instead of one JSON file, with one row per message. Repeated log lines and updated messages then count once by construction.
- **Config**: per model only the energy per 1,000 output tokens, plus one shared set of weights (`token_weights`) for input, cache write and cache read. No source gives those ratios per model, and the file is shorter and easier to tweak this way.
- **OpenCode**: newer versions store messages in the table `session_message` instead of `message`. The reader reads both; migrated messages have the same id in both and count once.
- **Packages**: `nativeapi` (tray, window, launch at login) instead of `tray_manager` and `window_manager`; the current versions of those are a thin layer over `nativeapi`.
- **Read access**: the app sandbox is off, and the engine is started explicitly at launch because the window starts hidden.

## Added after the first version

- The overview shows the number of tokens in the period, with input, output and cache (read plus written) listed separately.
- The comparisons are ladders per metric in `equivalents` (`energy`, `co2`, `water`): the app shows the largest step that fits at least once. The old single values (`car_co2_g_per_km` and so on) are ignored; if a ladder is missing, the built-in one applies.
- The window is 340×560 instead of 340×500.
- One selected metric applies everywhere: clicking the Energy, CO₂ or Water row sets it for the bar chart and the menu bar. It is the same setting as "Show in menu bar" on the assumptions screen.
- Hovering a bar in the chart highlights it and shows its day and value in the heading.
- New default values reach existing users: the app remembers a fingerprint of the defaults a config file is based on. An unedited file is replaced on start; for an edited file the assumptions screen offers to switch (with a backup) or to keep it.
- Read errors are written to `tokenfootprint.log` in the data folder, once per source while the error lasts.
- If the data folder cannot be written, the app still starts on the built-in values and says so.
- A Details screen lists the chosen period per model, for the selected metric. Per project is left out: the store keeps no project per message.
- The grid for CO₂ can be picked in the app from `grid.regions` in the config. A picked region replaces all three scenarios of `grid.co2_g_per_kwh`; the choice is stored in the settings, not in the config file.
- The split per tool follows the selected metric instead of always CO₂.
- The metric rows work with the keyboard and are announced as buttons.
- Tokens can be selected like the three metrics: the Tokens row then sets the bar chart, the Details screen, the split per tool and the menu bar. Tokens are counted, so they have no low–high range.
- CI runs the analyzer and the tests on every push; the Flutter version for CI and releases comes from `.fvmrc`.

## Known limitations

- The low–high range is very wide by design, because all low and all high assumptions are stacked.
- The weight of cache-read tokens dominates the result and has not been measured anywhere; it is derived from price ratios.
- Some default values were taken from search-result snippets rather than read on the source page; each value in `assets/factors.yaml` names its source.
- Windows and Linux have never been built or tested.
