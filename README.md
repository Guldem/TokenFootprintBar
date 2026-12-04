<div align="center">

<img src="macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png" width="96" alt="TokenFootprint icon">

# TokenFootprint

**See what your AI coding costs the planet, right in your menu bar.**

TokenFootprint reads the local logs of your AI coding tools and estimates the
energy, CO₂ and water behind your tokens.

<img src="docs/images/demo.gif" width="440" alt="Switching between today, week and month, hovering the bar chart, picking a metric and opening the assumptions">

</div>

## Features

- **Lives in the menu bar.** Today's estimate is always visible; click the leaf for the details.
- **Energy, CO₂ and water** for today, this week and this month, each with a low–high range.
- **Your tokens**, split into input, output and cache, so you can see what the estimate is based on.
- **Pick what you follow.** Click tokens, energy, CO₂ or water to show it in the bar chart and in the menu bar.
- **Per model**, so you can see which model your tokens and footprint come from.
- **Your grid.** Calculate CO₂ with the electricity grid of the United States, the European Union, the Netherlands or the world.
- **Comparisons that grow with you**, from teaspoons of water to Olympic swimming pools.
- **Every assumption is yours to change** in one commented YAML file. Saving it recalculates all history.
- **Private by design.** The app only reads local files and never connects to the network.
- **Native on macOS**, in light and dark, in English and Dutch.

<div align="center">
<img src="docs/images/overview-light.png" width="265" alt="Overview in light mode">
<img src="docs/images/overview-dark.png" width="265" alt="Overview in dark mode">
<img src="docs/images/assumptions-light.png" width="265" alt="Assumptions screen">
</div>

<sub>The images use made-up demo data and are rendered by `tool/make_demo_gif.sh`; the desktop around the window is an illustration.</sub>

## Supported tools

| Tool | Read from |
|---|---|
| Claude Code | `~/.claude/projects/**/*.jsonl` |
| OpenCode and OpenChamber | `~/.local/share/opencode/opencode.db` |

OpenCode and OpenChamber write to the same database, so the app shows them together as "OpenCode".

## Install

Requires macOS 14 or later.

### With Homebrew

```bash
brew install --cask guldem/tap/tokenfootprint
```

The app is not notarized by Apple, so macOS blocks the first launch. Allow it once:

```bash
xattr -dr com.apple.quarantine /Applications/TokenFootprint.app
```

Update with `brew upgrade` and remove with `brew uninstall --zap tokenfootprint` (the `--zap` also removes your config and history).

### Download

1. Download `TokenFootprint-macos.zip` from the [latest release](https://github.com/Guldem/TokenFootprintBar/releases/latest).
2. Unzip it and drag `TokenFootprint.app` to your Applications folder.
3. Open the app. macOS will refuse the first time, because the app is not notarized by Apple.
4. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
5. Open the app again. The leaf appears in the menu bar.

Prefer the terminal? This replaces steps 3 to 5:

```bash
xattr -dr com.apple.quarantine /Applications/TokenFootprint.app
```

```bash
open /Applications/TokenFootprint.app
```

To start the app automatically, click the leaf, choose **Assumptions…** and switch on **Launch at login**.

### Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later and Xcode. The exact version used for releases is in `.fvmrc`.

```bash
git clone git@github.com:Guldem/TokenFootprintBar.git
```

```bash
cd TokenFootprintBar
```

```bash
./tool/build_macos.sh
```

The app is then in `build/macos/Build/Products/Release/` and a zip for sharing in `dist/`.

### Uninstall

Quit the app (right-click the leaf → Quit), delete it from Applications and remove its data:

```bash
rm -r ~/Library/Application\ Support/TokenFootprint
```

## Using it

| | |
|---|---|
| **Period** | Today, Week (from Monday) or Month (calendar month). |
| **Tokens** | All tokens in the period, split into input, output and cache. Click the row to show tokens in the bar chart and in the menu bar. |
| **Energy, CO₂, water** | The large number is the mid scenario; the low–high range is next to it. Click a row to show it in the bar chart and in the menu bar. |
| **Comparisons** | Lines such as "≈ 3 buckets of water". The app picks the largest comparison that fits at least once. |
| **Bar chart** | The last 7 days. Hover a bar to see its day and value. |
| **Details…** | The period per model: the value, the share and the tokens, for the row you selected. |
| **Assumptions… → Grid for CO₂** | Pick the electricity grid the CO₂ is calculated with: United States, European Union, Netherlands or world. "From config" uses the low, mid and high values of the config file. |
| **Right-click the leaf** | A menu with Open and Quit. |

## These are estimates

No provider publishes energy use per token. Every value is derived from public sources and the uncertainty is large: the low and high scenarios can differ by a factor of 1,000. Read the number as an order of magnitude, not a measurement.

Not included: model training and hardware manufacturing.

Where every value comes from, how much to trust it and what was left out is written up in **[Assumptions and sources](docs/assumptions.md)**. In short: the data-centre and grid values come from provider reports and government statistics and are solid; the energy per token is the weak part.

## Change the assumptions

All assumptions live in one file, with the source next to each value:

```
~/Library/Application Support/TokenFootprint/factors.yaml
```

Open it with **Assumptions… → Open config file**. When you save, the app recalculates everything at once, including history. If the file contains an error, the last valid values stay active and the app tells you what is wrong. Delete the file to get the defaults back on the next start.

When an update brings new default values, a file you never edited is replaced automatically. An edited file is kept; the Assumptions screen then offers to switch (your file is saved as `factors.backup.yaml`) or to keep yours.

The calculation per scenario (low / mid / high):

```
weighted tokens = output + input × w_input + cache_write × w_cache_write + cache_read × w_cache_read
IT energy       = weighted tokens / 1000 × Wh per 1,000 output tokens of the model
energy          = IT energy × PUE
CO₂             = energy × CO₂ intensity of the grid
water           = IT energy × cooling water per kWh + energy × water for electricity generation per kWh
```

What you can change:

| Section | What it holds |
|---|---|
| `models` | Wh per 1,000 output tokens per model family, matched by pattern (`*opus*`), with a `default` for unknown models |
| `token_weights` | How much an input, cache-write or cache-read token costs relative to an output token |
| `datacenter` | PUE and cooling water per kWh |
| `grid` | CO₂ and water per kWh of electricity, and the `regions` you can pick in the app |
| `equivalents` | The comparison ladders per metric; add your own steps |

With coding tools, most tokens are cache reads. `token_weights.cache_read` therefore has the most influence on the result, and it has only been measured on small open models.

## Development

```bash
flutter test
```

```bash
flutter run -d macos
```

Set `TOKENFOOTPRINT_SHOW=1` in the environment to open the window right after launch. `./tool/make_demo_gif.sh` re-renders the README images (needs ffmpeg).

| Folder | Contents |
|---|---|
| `lib/core` | Calculation, config and storage; pure Dart |
| `lib/sources` | One reader per tool. For a new tool, implement `UsageSource` and add it in `sync.dart` |
| `lib/ui` | One shared layout (`popover.dart`) with a set of controls per platform (`Kit`) |
| `lib/app` | Controller, tray icon and window |
| `assets/factors.yaml` | Default values with sources |

The app stores the tokens per message in its own SQLite file (`usage.sqlite` next to the config). The tools' own logs are only read. When a tool's logs cannot be read, the reason is written to `tokenfootprint.log` in the same folder; the Assumptions screen then shows a button to open it.

Releases and the Homebrew cask are described in [packaging/homebrew/README.md](packaging/homebrew/README.md).

The design and the decisions behind it are in [docs/2026-12-01-tokenfootprint-design.md](docs/2026-12-01-tokenfootprint-design.md).

### Windows and Linux

The code is set up to be platform independent and has a Material screen for these platforms, but it has never been built or tested there.

## Credits

Inspired by [PokeTokenBar](https://github.com/chattymin/PokeTokenBar).

## License

MIT, see [LICENSE](LICENSE).
