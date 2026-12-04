# Assumptions and sources

Every number TokenFootprint shows comes from the values in [`assets/factors.yaml`](../assets/factors.yaml). This document explains where each value comes from, how much to trust it, and what was deliberately left out.

Sources were last checked on **1 December 2026**. For each one, the source page or paper itself was opened and read. Where that failed, it says so.

## The short version

- **No provider publishes energy per token.** Anthropic has published no energy, water or carbon figure per token or per query for Claude. Everything about the models is derived from third-party estimates and from lab measurements on small open models.
- **The data-centre and grid values are solid.** They come from the providers' own reports and from government statistics.
- **The per-token values are not.** Published estimates for the same class of model differ by a factor of 25, and the cost of cached tokens, which dominates coding work, has only been measured on models of 7–8 billion parameters.
- **The mid scenario is the best single guess.** The low and high scenarios stack every assumption in the same direction, so they are bounds, not likely outcomes.

| Group | Confidence | Why |
|---|---|---|
| Data centre (PUE, cooling water) | High | Reported yearly by Google, AWS and Microsoft |
| Grid (CO₂, water per kWh) | High | EPA, Ember, Lawrence Berkeley National Laboratory |
| Comparisons (car, household, …) | High | Mostly Dutch reference sources |
| Energy per output token | Low | Third-party estimates that differ 25× |
| Weight of input and cache tokens | Very low | Measured on small open models only |
| Scaling between model tiers | Very low | Assumed from API price ratios |

## How the estimate is built

Per scenario (low / mid / high):

```
weighted tokens = output + input × w_input + cache_write × w_cache_write + cache_read × w_cache_read
IT energy       = weighted tokens / 1000 × Wh per 1,000 output tokens of the model
energy          = IT energy × PUE
CO₂             = energy × CO₂ intensity of the grid
water           = IT energy × cooling water per kWh + energy × water for electricity generation per kWh
```

A worked example for one busy hour with an Opus-class model: 10,000 output tokens, 500 input tokens, 300,000 cache-write tokens and 10 million cache-read tokens.

| | Low | Mid | High |
|---|---|---|---|
| Weighted tokens | 11,361 | 33,005 | 437,045 |
| IT energy | 1.9 Wh | 28 Wh | 1,879 Wh |
| Energy (× PUE) | 2.1 Wh | 32 Wh | 2,631 Wh |
| CO₂ | 0.2 g | 11 g | 1,500 g |
| Water | 3 mL | 148 mL | 15.6 L |

In the mid scenario, 60% of the weighted tokens are cache reads. In the high scenario it is 92%. That is why `cache_read` matters more than any other value.

## Energy per output token (`models`)

The values are **IT energy before data-centre overhead**, in Wh per 1,000 output tokens. The app applies PUE afterwards, so figures that already include overhead were divided by it first.

### What the sources say

| Source | What it is | Published figure | Implied Wh per 1,000 output tokens | Includes overhead? |
|---|---|---|---|---|
| [EcoLogits](https://ecologits.ai/latest/methodology/llm_inference/) | Bottom-up model fitted to GPU benchmarks (H100, batch 64) | A formula; no input tokens | ~0.1 for a 100B-parameter model | PUE yes, idle no |
| [Epoch AI](https://epoch.ai/gradient-updates/how-much-energy-does-chatgpt-use) (Feb 2025) | Calculation for GPT-4o | 0.3 Wh for 500 output tokens | 0.6 | Yes, ~10–20% |
| [OpenAI / Sam Altman](https://blog.samaltman.com/the-gentle-singularity) (Jun 2025) | Statement, no method | 0.34 Wh per average query | ~0.7 if a query is 500 tokens | Unknown |
| [Google](https://arxiv.org/abs/2508.15734) (Aug 2025) | Measured in production | 0.24 Wh per median Gemini text prompt | Not derivable: no token count given | Yes: idle, CPU, PUE 1.09 |
| [Jegham et al.](https://arxiv.org/abs/2505.09598) v6 (Nov 2025) | Estimated from API latency and assumed hardware | GPT-4o 1.2 Wh, Claude 3.7 Sonnet 3.0 Wh for 1k in / 1k out | 1.2 and 3.0 | PUE yes, idle no |
| [Mistral](https://mistral.ai/news/our-contribution-to-a-global-environmental-standard-for-ai) (Jul 2025) | Life-cycle analysis of Mistral Large 2 | 1.14 g CO₂e and 45 mL per 400-token answer | No energy figure published | Includes manufacturing |

Google's figure is the only one measured in production, and it is in line with Epoch's calculation if a median prompt produces a few hundred tokens.

### What the config uses

| Row | Low | Mid | High | Basis |
|---|---|---|---|---|
| Sonnet-class, `gemini*pro*`, `default` | 0.1 | 0.5 | 2.6 | EcoLogits; Epoch 0.6 without ~15% overhead; Jegham's Claude 3.7 Sonnet 2.99 without PUE 1.14 |
| `gpt-*` | 0.1 | 0.5 | 2.8 | As above; high is Jegham's GPT-4.1 (3.16 without PUE 1.12) |
| `*haiku*` | 0.03 | 0.17 | 2.6 | One third of Sonnet, by price. High equals Sonnet: Jegham et al. found Claude 3.5 Haiku no cheaper |
| `gemini*flash*` | 0.03 | 0.17 | 0.9 | One third of Sonnet-class, by price |
| `*opus*` | 0.17 | 0.85 | 4.3 | 1.7× Sonnet, by price |
| `*fable*`, `*mythos*` | 0.35 | 1.7 | 8.6 | 2× Opus |

**Scaling by price is an assumption, not a finding.** API prices reflect margins and demand as well as compute. No source measures how energy differs between the tiers of one provider. For the tier above Opus nothing is published at all.

**The models have moved on.** The newest model in any of these sources is from early 2025. The estimates are applied unchanged to current models.

## Input and cache tokens (`token_weights`)

These weights say how much energy one token of each kind costs relative to one output token.

### What has been measured

All of these are on open models of 7–8 billion parameters on a single GPU. None is a measurement of a frontier model in production.

| Source | Setup | Finding |
|---|---|---|
| [Ruf & Detyniecki, "The Cost of Context"](https://arxiv.org/abs/2610.19819) (Oct 2026) | Llama 3.1 8B and Qwen 2 7B, A100, no batching | An output token costs ~850× an input token with vLLM, ~155–220× with plain Hugging Face |
| ["The SIMPLE Law for Energy Cost of LLM Inference"](https://arxiv.org/abs/2611.03330) (Nov 2026) | Llama 3.1 8B, H100 | Input ≈ 1/11 of an output token at 5k context, ≈ 1/130 at 68k. Caching 63k of 68k tokens cuts prefill energy by 93%, but the request still costs 4.8× a short one |
| ["The Illusion of Power Capping in LLM Decode"](https://arxiv.org/abs/2605.11999) (May 2026) | H200, vLLM | Uncached prefill 10–14 mJ per token; a prefix-cache hit under 0.5 mJ per token |

Two things follow.

**A cache hit is cheap to load.** The prompt does not have to be computed again, which saves more than 90% of the prefill energy.

**A cached token is not free afterwards.** Every generated token attends over the whole context, cached or not. In the SIMPLE paper's example, one extra output token costs 0.20 J at 5k context and 2.35 J at 68k. Spread over the 63k cached tokens, that is about 8 mJ per cached token, or 4% of an output token.

### What the config uses

| Weight | Low | Mid | High | Basis |
|---|---|---|---|---|
| `input` | 0.0012 | 0.01 | 0.09 | 1/850 (Ruf); middle of the measured range; 1/11 (SIMPLE at 5k) |
| `cache_write` | 0.0012 | 0.01 | 0.09 | Same as input: the prompt is fully computed the first time. The cost of storing the cache is not measured |
| `cache_read` | 0.0001 | 0.002 | 0.04 | Prefill of a cache hit only; between the two; SIMPLE's 8 mJ per cached token against 0.2 J per output token |

The low and high values for `cache_read` combine numbers from different papers and setups. They mark the edges of what the measurements allow, not a measured ratio.

**Not used:** Epoch AI's calculation implies that an input token costs a third to two thirds of an output token for very long prompts (2.5 Wh for 10k input tokens, 40 Wh for 100k). That comes from a theoretical model with quadratic attention cost and is far above every measurement, so it is left out. If it were right, the estimates here would be much too low.

**Single-stream bias:** the Ruf measurements decode one request at a time, which makes output tokens look expensive. With batching, as in production, input tokens are relatively dearer. That pushes towards the mid and high values.

## Data centre (`datacenter`)

Claude runs on AWS, Google Cloud and Microsoft's cloud; which share goes where is not published.

### PUE: total facility energy divided by IT energy

| Value | Scenario | Source | Year |
|---|---|---|---|
| 1.09 | Low | [Google, global fleet](https://www.datacenters.google/efficiency) | 2025 |
| 1.14 | Mid | [AWS, global](https://sustainability.aboutamazon.com/products-services/aws-cloud) | 2025 |
| 1.4 | High | Average of all US data centres, [LBNL 2024 report](https://eta-publications.lbl.gov/sites/default/files/2024-12/lbnl-2024-united-states-data-center-energy-usage-report_1.pdf) | 2023 |

For reference: Microsoft reports 1.17 (FY25). AWS regions range from 1.07 to 1.46. The industry average in the Uptime Institute's 2026 survey is 1.52, but that describes older enterprise data centres and is not used.

### Cooling water: litres per kWh of IT energy (WUE)

| Value | Scenario | Source | Year |
|---|---|---|---|
| 0.12 | Low | AWS, global (same page as above) | 2025 |
| 0.30 | Mid | [Microsoft](https://datacenters.microsoft.com/sustainability/efficiency/) 0.27 (FY25); US average 0.36 (LBNL) | 2023–2025 |
| 1.15 | High | Google fleet, in [Google's AI paper](https://arxiv.org/abs/2508.15734) | 2023–2024 |

These are not like for like: AWS reports water withdrawn, Google water consumed, and Microsoft does not say. A figure of 1.8 L/kWh that is often quoted comes from a 2016 modelling assumption per kWh of total site energy and is not used.

## Electricity grid (`grid`)

### CO₂ intensity, in g CO₂e per kWh

| Value | Scenario | Source | Year |
|---|---|---|---|
| 94 | Low | Google's market-based factor ([Google's AI paper](https://arxiv.org/abs/2508.15734)) | 2024 |
| 350 | Mid | US average, [EPA eGRID2023](https://www.epa.gov/egrid/summary-data): 770.9 lb/MWh | 2023 |
| 570 | High | Coal-heavy US subregion SRMW, eGRID2023: 1,248.6 lb/MWh | 2023 |

The low value is not a physical grid: it is what remains after Google subtracts the clean energy it buys. Google's location-based factor is 345, almost the US average.

The mid value is per kWh generated. Per kWh delivered it is about 365, after 4.2% grid losses. eGRID2023 is the latest edition.

For reference, from [Ember's Global Electricity Review 2026](https://ember-energy.org/latest-insights/global-electricity-review-2026/): world 458, United States 384, EU 210, India 670 (all 2025). If you assume your requests are served from Europe, pick the European Union under **Assumptions… → Grid for CO₂**.

### Grids you can pick in the app (`grid.regions`)

A picked region replaces the low, mid and high value above by one number, so the CO₂ range then only reflects the uncertainty in energy. No provider says where a request is served, so read a region as "what if this ran there", not as a measurement.

| Region | g CO₂e per kWh | Source | Year |
|---|---|---|---|
| United States | 350 | EPA eGRID2023, the mid value above (Ember: 384) | 2023 |
| European Union | 210 | Ember, Global Electricity Review 2026 | 2025 |
| Netherlands | 262 | [Electricity Maps, 2025 review](https://www.electricitymaps.com/grid-in-review-2025/the-netherlands): 262.2, flow-traced (Ember for 2023: 268.5) | 2025 |
| World | 458 | Ember, Global Electricity Review 2026 | 2025 |

The Dutch value was taken from a search summary of the Electricity Maps page, not read on the page itself.

### Water for electricity generation, in litres per kWh

| Value | Scenario | Source |
|---|---|---|
| 1.3 | Low | Texas, in [Li et al., "Making AI Less Thirsty"](https://arxiv.org/abs/2304.03271) |
| 4.35 | Mid | US average 2023, LBNL 2024 report (weighted by data-centre location: 4.52) |
| 5.1 | High | AWS regions as used by Jegham et al. (5.11); Arizona is 4.96 in Li et al. |

All three are water consumed, not withdrawn; withdrawal is about 14 times higher in Li et al.. Li et al. use 3.14 for the US average and call it conservative. In the mid scenario this off-site water is more than 90% of the total, so the water estimate depends mainly on this value.

## Comparisons (`equivalents`)

These only translate the totals into something tangible; they do not affect the estimate.

| Comparison | Value | Source |
|---|---|---|
| Km by car | 190 g CO₂e | Average Dutch car, fuel unknown, including fuel production ([co2emissiefactoren.nl, 2026](https://co2emissiefactoren.nl/factoren/2026/13/personenvervoer/)). Tailpipe only: 142 g |
| Car trip Amsterdam–Paris | 95 kg | 502 km by road at 190 g/km |
| Flight Amsterdam–New York | 920 kg | 5,863 km at 0.157 kg per passenger-km (same list, intercontinental), one way, one passenger |
| Household electricity | 2,430 kWh per year, 6.7 kWh per day | [Milieu Centraal](https://www.milieucentraal.nl/energie-besparen/inzicht-in-je-energierekening/gemiddeld-energieverbruik/) |
| Laundry load | 0.7 kWh | Derived from the EU energy-label formula for a 7 kg machine, class C–E. No source gives a per-cycle figure directly |
| Phone charge | 20 Wh | A ~14 Wh battery at about 70% charging efficiency ([iFixit](https://www.ifixit.com/News/94409/wireless-charging-trading-efficiency-for-convenience)) |
| Litre of water boiled | 110 Wh | 99 Wh by physics (15 °C to 100 °C), about 90% kettle efficiency. No rigorous source for the efficiency |
| Minute of an LED bulb | 0.13 Wh | An 8 W bulb, the replacement for 60 W |
| Bathtub | 140 L | [Milieu Centraal](https://www.milieucentraal.nl/energie-besparen/duurzaam-warm-water/besparen-onder-de-douche/) |
| Bucket, teaspoon | 10 L, 5 mL | Common sizes |
| Glass of water | 0.2 L | Convention; no source found |
| Tank truck | 30,000 L | Typical range 21,000–44,000 L |
| Olympic swimming pool | 2,500,000 L | 50 × 25 × 2 m minimum |

## What is not included

- **Training** the models.
- **Manufacturing** the servers, chips and buildings.
- **Your own computer** and the network in between.
- **Tokens the logs do not show**, such as usage in other tools.

The estimate therefore covers only the electricity and water of answering your requests.

## Known weaknesses

1. **Frontier models are extrapolated from small ones.** The token weights come from 7–8B models on one GPU. Whether the ratios hold for models a hundred times larger, served in batches, is unknown.
2. **Mixed boundaries.** Some per-query sources include idle servers, others do not. The config removes the stated data-centre overhead from each source but cannot correct for the rest.
3. **Per-query figures hide the prompt.** Estimates such as Epoch's assign all energy to the output tokens of a short chat. The app adds the cost of input and cache tokens on top, which counts a short prompt twice. For coding work with long contexts that error is small.
4. **Price is not energy.** The differences between Haiku, Sonnet, Opus and above are assumed.
5. **Location is unknown.** The mid scenario assumes US data centres on an average US grid.
6. **Sources that could not be opened.** Google's 2026 environmental report (too large), the World Aquatics pool rules, and the EU-wide grid figures of the European Environment Agency. The figures used instead are named in the tables above.

## Changing a value

Open the file through **Assumptions… → Open config file** in the app, change the value and save. The app recalculates all history at once. If you find a better source, the comments in the file show which value it replaces.
