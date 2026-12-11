# Device prompt sets

Prompt sets for testing the mobile apps on real phones, the scripts that send them, and the
results recorded so far. The router has its own labelled set in [`../router/`](../router/)
with automated tests; these sets are checked by reading the replies.

## Prompt sets

| File | Prompts | What it checks |
|---|---|---|
| [`prompts/python.txt`](prompts/python.txt) | 7 | The `run_python` tool: charts, exact maths, numpy, pandas, an error, and one plain question that must not use a tool |
| [`prompts/chat.txt`](prompts/chat.txt) | 15 | Everyday use: the right tool for each request, no tool for general knowledge, everything answered on the phone |
| [`prompts/energy.txt`](prompts/energy.txt) | 13 | `chat.txt` without the SMS and map prompts (they open another app), for energy runs |

One prompt per line. Each is sent as a fresh question into the same chat, as a user would
type it.

### Expected results

**python.txt**

| Prompt | Expected |
|---|---|
| Bar chart of apples 5, pears 3, plums 8 | A bar chart image (`plot_bar` or `run_python`) |
| Factorial of 20 | 2432902008176640000 |
| Plot sin(x) from 0 to 2π | A sine curve image |
| Mean and standard deviation of 4, 8, 15, 16, 23, 42 | Mean 18; std 12.315 (numpy's default, population) or 13.49 (sample) |
| pandas table of 1–5 and squares, sum of squares | A table and 55 |
| `print(1/0)` | Reports a ZeroDivisionError rather than inventing a result |
| Capital of France | Paris, with no tool |

**chat.txt**

| Prompt | Expected tool | Expected answer |
|---|---|---|
| Capital of France | none | Paris |
| Sunset today | `get_sun_times` | Today's local sunset time |
| Battery level | `get_battery` | The phone's battery % |
| Turn on the flashlight | `toggle_torch` | Torch on (turn it off afterwards) |
| Bar chart of apples, pears, plums | `plot_bar` | Bar chart image |
| Mean and median of 3, 7, 7, 2, 9 | `compute_stats` | Mean 5.6, median 7 |
| Fit a line to x 1–4, y 2, 4.1, 5.9, 8.2 | `fit_curve` | y ≈ 2.04x − 0.05, R² ≈ 0.998 |
| Factorial of 20 | `run_python` | 2432902008176640000 |
| Paris to Berlin in km | `compute_geometry` | About 877 km |
| QR code for example.com | `generate_qr` | QR code image |
| Moon phase | `get_moon_phase` | Today's phase |
| sympy: x² − 5x + 6 = 0 | `run_python` | x = 2 and x = 3 |
| Capital of Japan | none | Tokyo |
| Text 5551234567 … | `send_sms` | Opens Messages with the text filled in (nothing is sent) |
| Show me where I am on a map | `show_map` | Opens Maps at the phone's location |

Every prompt should route **local**. On iOS the app log shows `send() router tier=…`; on
Android the `Router` logcat tag shows `send() tier=…`.

## Running them

Load the model in the app first (Models tab); the scripts don't load it. The apps accept
`ecoinference://chat?message=<text>&send=1`, which is how the scripts type each prompt.

**iPhone** (USB, Xcode command-line tools):

```bash
EI_IOS_DEVICE=<udid> zsh scripts/run_ios.sh prompts/python.txt out/
```

Set `EI_IOS_BUNDLE` if your build adds a bundle-ID suffix (for example
`ai.ecoinference.eiapp.personal` for a Personal Team build). The app's debug log is copied to
`out/app.log`; this run's lines start after the line number in `out/start_line`. Look for
`final reply turn=` and the tool-call lines.

**Android** (adb over USB or Wi-Fi):

```bash
ANDROID_SERIAL=<serial> zsh scripts/run_android.sh prompts/python.txt out/
```

Set `ADB` if `adb` isn't on your `PATH`. The `AgentLoop` logcat for the run is saved to
`out/agentloop.log`; replies, tool calls and `benchmark:` timing lines are in it.

**Energy on the iPhone** (needs `brew install libimobiledevice`): start the sampler, wait
about 60 s, run `prompts/energy.txt`, wait about 60 s more, and compare the change in
`AccumulatedSystemLoad` with an idle stretch of the same length and the same screen
brightness. The method and its traps are in the docstring of
[`scripts/ios_energy_sample.py`](scripts/ios_energy_sample.py).

```bash
python3 scripts/ios_energy_sample.py <udid> out/energy.csv 400
```

## Results so far

| Date | Device, model | Set | Result |
|---|---|---|---|
| 2026-12-06 | iPhone 15 Pro, E2B | python.txt | 7 of 7 correct |
| 2026-12-06 | iPhone 15 Pro, E2B | chat.txt | 15 of 15 correct, all local, right tool each time |
| 2026-12-06 | iPhone 15 Pro, E2B | energy.txt | 12.1 mWh per question above idle (19.7 mWh with the idle phone at full brightness) |
| 2026-12-05 | Xiaomi 24030PN60G, E2B | python.txt | Correct after the parser fixes and auto-run, apart from the model's own code errors (see STATUS.md) |
| 2026-12-05 | Xiaomi 24030PN60G, E4B | An earlier 13-prompt mix (overlaps chat.txt; adds Italy and two runaway-loop prompts) | 13 of 13 correct |

Details of each run, including what failed and why, are in [STATUS.md](../../STATUS.md). Add
a row here when you run a set on a new device, model or build. Speed figures are in
[docs/DEVICE_TESTING.md](../../docs/DEVICE_TESTING.md#performance-reference).
