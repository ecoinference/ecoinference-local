# Device prompt sets

Prompt sets for testing the mobile apps on real phones, the scripts that send them and
score the replies, and the results recorded so far. The router has its own labelled set in
[`../router/`](../router/) with automated tests.

## Prompt sets

| File | Prompts | What it checks |
|---|---|---|
| [`prompts/python.jsonl`](prompts/python.jsonl) | 7 | The `run_python` tool: charts, exact maths, numpy, pandas, an error, and one plain question that must not use a tool |
| [`prompts/chat.jsonl`](prompts/chat.jsonl) | 15 | Everyday use: the right tool for each request, no tool for general knowledge |
| [`prompts/energy.jsonl`](prompts/energy.jsonl) | 13 | `chat.jsonl` without the SMS and map prompts (they open another app), for energy runs |
| [`prompts/maths.jsonl`](prompts/maths.jsonl) | 40 | **Tools on vs off:** arithmetic, percentages and money, statistics, unit conversions, counting and algebra, each with an exact answer. None of them mention Python, so with tools on it also measures how often the model reaches for a tool by itself |

Each line is one prompt with what a correct reply must contain:

```json
{"id": "c06", "prompt": "What are the mean and median of 3, 7, 7, 2, 9?",
 "tools": ["compute_stats", "run_python"], "numbers": [5.6, 7], "tol": 0.002}
```

| Field | Meaning |
|---|---|
| `tools` | Acceptable tools (any one of them must be called); `[]` = must answer without a tool; absent = not checked |
| `numbers` | Every one must appear in the reply |
| `any_numbers` | At least one must appear (e.g. population or sample standard deviation) |
| `tol` | Relative tolerance for the numbers; absent = exact (integers must match digit for digit) |
| `text` | Regular expression the reply must match, case-insensitive |

The maths answers were computed in Python, not typed by hand. Scoring is lenient in one
direction: a number counts if it appears anywhere in the reply, so a reply that shows its
working can pass on an intermediate value. That favours answers given *without* a tool, so
the tools-on advantage it measures is, if anything, understated.

## Running a set

Load the model in the app first (Models tab); the scripts don't load it. They type each
prompt with the deep link `ecoinference://chat?message=<text>&send=1`.

**iPhone** (USB, Xcode command-line tools):

```bash
EI_IOS_DEVICE=<udid> zsh scripts/run_ios.sh prompts/chat.jsonl out/
```

```bash
python3 scripts/score.py prompts/chat.jsonl out/app.log --start-line $(cat out/start_line)
```

Set `EI_IOS_BUNDLE` if your build adds a bundle-ID suffix (for example
`ai.ecoinference.eiapp.personal` for a Personal Team build).

**Android** (adb over USB or Wi-Fi):

```bash
ANDROID_SERIAL=<serial> zsh scripts/run_android.sh prompts/chat.jsonl out/
```

```bash
python3 scripts/score.py prompts/chat.jsonl out/agentloop.log
```

Set `ADB` if `adb` isn't on your `PATH`.

`score.py` prints PASS or FAIL per prompt with the reason, then the total, how many replies
used a tool and how many were answered on the device. Add `--results results.csv --label
"iPhone 15 Pro, E2B"` to append a summary row to a CSV. Its own tests:
`python3 -m unittest scripts/test_score.py`.

## Tools on vs off (`maths.jsonl`)

Run the maths set twice on the same phone and model, once in each benchmark mode, set with
`EI_BENCH`:

```bash
EI_IOS_DEVICE=<udid> EI_BENCH=notools zsh scripts/run_ios.sh prompts/maths.jsonl out-notools/
```

```bash
EI_IOS_DEVICE=<udid> EI_BENCH=tools zsh scripts/run_ios.sh prompts/maths.jsonl out-tools/
```

Then score each folder as above (same for Android with `run_android.sh`).

What the switch does (the deep link's `bench=` parameter, in both apps):

- **Every question stays on the phone.** The router is skipped, so the run measures the local
  model, not the routing.
- **`bench=notools`** gives the model no tool list and runs no tools, not even the Python
  auto-run. It answers from its own knowledge and arithmetic.
- **`bench=tools`** is normal use: the full tool list, and the model decides for itself
  whether to call one.
- **Memory.** Android answers each benchmark question on its own, with no earlier turns. The
  iPhone starts the model's memory fresh when the mode changes, then keeps one conversation
  for the rest of the run, clearing it near the context limit as in normal use (resetting
  before every question is unreliable on iOS; see
  [ENGINEERING_NOTES.md §2](../../docs/ENGINEERING_NOTES.md)).

## Energy on the iPhone

Needs `brew install libimobiledevice`. Start the sampler, wait about 60 s, run
`prompts/energy.jsonl`, wait about 60 s more, and compare the change in
`AccumulatedSystemLoad` with an idle stretch of the same length and screen brightness. The
method and its traps are in the docstring of
[`scripts/ios_energy_sample.py`](scripts/ios_energy_sample.py).

```bash
python3 scripts/ios_energy_sample.py <udid> out/energy.csv 400
```

## Results so far

| Date | Device, model | Set | Result |
|---|---|---|---|
| 2026-12-06 | iPhone 15 Pro, E2B | python | 7 of 7 correct |
| 2026-12-06 | iPhone 15 Pro, E2B | chat | 15 of 15 correct, all local, right tool each time |
| 2026-12-06 | iPhone 15 Pro, E2B | energy | 12.1 mWh per question above idle (19.7 mWh with the idle phone at full brightness) |
| 2026-12-05 | Xiaomi 24030PN60G, E2B | python | Correct after the parser fixes and auto-run, apart from the model's own code errors (see STATUS.md) |
| 2026-12-05 | Xiaomi 24030PN60G, E4B | An earlier 13-prompt mix (overlaps chat; adds Italy and two runaway-loop prompts) | 13 of 13 correct |
| — | — | maths, tools off vs on | Not run yet |

These were checked by reading the logs, before `score.py` existed. Details of each run,
including what failed and why, are in [STATUS.md](../../STATUS.md). Add a row when you run a
set on a new device, model or build. Speed figures are in
[docs/DEVICE_TESTING.md](../../docs/DEVICE_TESTING.md#performance-reference).
