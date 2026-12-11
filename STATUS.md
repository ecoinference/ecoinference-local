# EcoInference — Project Status

This file is the cross-session, cross-machine status board for this repo. The user runs
Claude Code across three machines against this same GitHub repo:
- **This machine (macOS)** — mobile (iOS + Android) and the macOS build of the Electron
  desktop app.
- **Windows 11 ARM64 machine** — Windows desktop build (Snapdragon NPU path).
- **Windows 11 x64 machine** — Windows desktop build (x64 path).

**Convention:** before starting work in a new session, `git pull` and read this file — don't
trust any prior session's memory of "what's done" without checking `git log` too, since work
may have landed from another machine. After finishing meaningful work, update the relevant
section below, commit, and push, so the next session (on any machine) starts from an accurate
picture. Keep entries short and factual — this is a status board, not a design doc.

Last updated: 2026-12-06, from the macOS/mobile machine.

**Companion docs.** This file is *what happened and when*. Two others cover *why things are
the way they are* — read them before touching inference, tool calling, theming or device
work:
- **[docs/ENGINEERING_NOTES.md](docs/ENGINEERING_NOTES.md)** — architecture, hard-won
  constraints, and the reasoning behind decisions that look arbitrary from the code alone.
- **[docs/DEVICE_TESTING.md](docs/DEVICE_TESTING.md)** — build/install/debug commands per
  platform, the traps in each, and measured performance numbers.
- **[docs/](docs/README.md)** — nine more: routing, case studies of expensive bugs, desktop/Electron,
  infrastructure (B2/Cloudflare/Firebase/IAM), prior art, licensing rationale, model
  evaluations, related projects, and the fine-tuning roadmap.
- **[FUTURE_ENHANCEMENTS.md](FUTURE_ENHANCEMENTS.md)** — everything known to be incomplete,
  deferred, or blocking.

---

## Repository

### 2026-12-10 — Device scoring and a tools-on vs tools-off maths benchmark
- `tests/device/scripts/score.py` scores a run from the app log (iPhone app.log or Android
  logcat): PASS/FAIL per prompt with the reason, tool use and on-device counts, optional
  CSV row. Prompt sets are now JSONL with expected tools, numbers or text; unit-tested
  (`test_score.py`).
- New `prompts/maths.jsonl`: 40 questions with exact answers (computed in Python), none
  mentioning Python.
- **App change, both platforms:** the chat deep link takes `bench=tools|notools`. Bench
  turns skip the router (always local); `notools` drops the tool list from the system
  prompt and runs no tools or auto-run. Android answers each bench question alone; iOS
  starts fresh when the mode changes, then keeps one conversation. The iOS "final reply"
  log line now keeps 600 characters (was 160) and Android logs the same line, so both can
  be scored. iOS unit tests (79) and the Android build and unit tests pass; **not yet run
  on a phone.**

### 2026-12-10 — Device prompt sets in the repo
- `tests/device/`: the Python (7), chat (15) and energy (13) prompt sets used on the iPhone
  and Xiaomi, with expected answers, the deep-link run scripts for both phones (device IDs
  now come from environment variables) and the iPhone energy sampler. They had lived only in
  a scratch folder, which a reboot wiped; recovered from the session transcript.
- `docs/DEVICE_TESTING.md` performance reference now has the iPhone 15 Pro and Xiaomi rows
  (E2B: 25–32 tokens/s on the iPhone; 0.6–1.6 s to first token and ~19–20 chunks/s on the
  Xiaomi), not just the old Lenovo tablet.

### 2026-12-06 — Issues turned on
- GitHub Issues are enabled; README, CONTRIBUTING and FORKING say so. Security reports still go
  privately via SECURITY.md. Released `mobile-v1.1.0` (tag on 531ee20, GitHub Release with
  notes, no binaries).

### 2026-12-06 — Pull requests accepted again
- The repo now takes pull requests; the maintainer reviews open PRs a couple of times a week.
  PRs were switched on in the GitHub settings (only rebase merging is allowed; auto-merge
  off), the `close-pull-requests.yml` workflow was deleted, and README, CONTRIBUTING, FORKING,
  docs/README and docs/LICENSING_RATIONALE were updated. Issues stayed off until the entry above.
- Contributions come in under MIT (inbound = outbound, stated in CONTRIBUTING). Outside
  patches keep their authors' copyright, so relicensing away from MIT would now need their
  agreement or a CLA — see docs/LICENSING_RATIONALE.md.
- The ecoinference.ai homepage was updated to match the same day (ei-website `f462230`,
  deployed and checked live).

---

## Mobile (iOS + Android)

### 2026-12-06 — Mobile apps 1.1.0
- iOS 1.1.0 (build 2) and Android 1.1.0 (versionCode 2), the first version bump since 1.0;
  desktop stays 0.2.0. Merged to `main` via PR #1 (rebase) on 2026-12-06; tagged `mobile-v1.1.0`.

### 2026-12-06 — Lowercase questions went to the cloud (router, both platforms)
- **Seen on the Xiaomi:** "what is the smallest planet" and "what is the capital of france?"
  routed to cloud on the sensitive-domain rule; "What is the smallest planet" (capital W,
  with or without "?") stayed local. All 42 exemplars start lowercase, so a lowercase prompt
  scored higher in every category; the thresholds were tuned on a corpus that is 52/54
  capitalised. Android now logs each routing decision (`Router` tag), as iOS did.
- **Fix:** `ExemplarScorer.normalizePrompt` (both platforms) capitalises the first letter of
  the prompt before embedding; exemplars keep `normalize` alone. The model still sees the
  text as typed. Corpus gained `lc-01` and `lc-02` (lowercase, must stay local); unit tests
  added.
- **On-device corpus, both phones:** 56 cases, 0 labeled regressions, known misses 11/15
  (unchanged); lc-01/lc-02 sensitive scores 0.054–0.058 and 0.149 (threshold 0.25).
  Embed median 8 ms Xiaomi, 18.2 ms iPhone.

### 2026-12-06 — Gemini cloud: overloaded and slow (both platforms changed)
- **Seen on the iPhone:** "retry with cloud" showed `Gemini API error 503: The model is
  overloaded`, then (next try) timed out: iOS used the 15 s router timeout even for a cloud
  answer the user asked for, and non-streaming `gemini-flash-latest` sends nothing until its
  whole answer is ready. The Mac reached the API in 90 ms, and a bad key would fail at once
  with 400/403, so neither the network nor the key was the cause.
- **Fix:** `GeminiService.chat` retries once after 1.5 s on 429/500/503, then tries
  `gemini-flash-lite-latest`. A user-requested cloud answer waits 60 s (Android already did)
  and on timeout moves to the lighter model; router-chosen turns keep 15 s and fall back
  on-device. Every attempt is now in the app log (model, seconds, or the HTTP error).
- **Then made `gemini-flash-lite-latest` the default cloud model** (both platforms);
  `gemini-flash-latest` is now the backup, tried only when lite answers busy. Timeouts just
  fail (user-requested cloud waits 60 s; router-chosen 15 s, then on-device).
- **Verified on the iPhone:** cloud retry answered by lite in 0.5 s and 1.6 s (54 and 1,140
  chars); `gemini-flash-latest` had needed tens of seconds. Not yet seen: a busy answer
  retried or a switch to the backup model.

### 2026-12-06 — Energy per question, iPhone 15 Pro (E2B)
- **Result:** 13 everyday questions (11 with a tool, the 15-prompt chat set minus SMS and map)
  used **12.1 mWh (43.5 J) per question above idle**, about 4.5 W over ~10 s of answering;
  19.7 mWh per question including the idle phone at full screen brightness (~1.97 W idle;
  0.8 W with the screen dimmed). A 2,812 mAh battery (~10.8 Wh) covers ~900 such questions.
  Google's published median Gemini text prompt (May 2025) is 0.24 Wh comprehensive, 0.10 Wh
  accelerators only: local is ~1/20 and ~1/8 of those. Added to the Kiraa one-pager.
- **Method:** `idevicediagnostics -u <udid> ioregentry AppleSmartBattery` over USB →
  `PowerTelemetryData`. Use `AccumulatedSystemLoad` (mW summed once a second, so Δ/3600 = mWh;
  `SystemLoadAccumulatorCount` counts seconds). It is the phone's own consumption, unaffected
  by charging. Do **not** use `AccumulatedSystemEnergyConsumed` (µWh, power *in* from the
  cable): the Mac's USB port can't cover the 9–12 W answer peaks, the battery makes up the
  gap and recharges afterwards, so that counter reads ~2× too high after a run. Values
  refresh every 20 s, so measure a batch with ~60 s idle before and after and keep screen
  brightness fixed. The app-log polling during the run (devicectl copy every 6 s) is
  included in the figure.

### 2026-12-06 — Python tool on the iPhone 15 Pro with E2B (build 6812742)
- 7 of 7 correct: bar chart (via matplotlib), 20! = 2432902008176640000, sin(x) plot, numpy
  mean 18.0 / std 12.3153, pandas sum of squares 55, `print(1/0)` → ZeroDivisionError, France.
- E2B called `run_python` itself every time, so the auto-run of python blocks never fired on
  the iPhone; that path is verified on the Xiaomi only.
- **Router corpus on the iPhone** (`AIiOSDeviceTests`, with the recency-cue gate): 54 cases,
  0 labeled regressions, known misses converted 11/15 (tuning split 8/11); embed latency min
  15.8 / median 18.6 / max 221.0 ms. Same as the Xiaomi (11/15); the earlier iPhone 13/15 was
  before the gate. Closes the iPhone re-run owed since the gate landed.
- **15 chat prompts via deep link (E2B):** all correct, all routed local, each with the right
  tool (or none for the capitals): sunset 16:36, battery, flashlight, bar chart, mean/median,
  line fit (2.04x − 0.05, R² 0.998), factorial, Paris–Berlin 877 km, QR code, moon phase,
  sympy roots 2 and 3, SMS and map replying directly. Chat memory cleared once (turn 11,
  ~3,036 of 4,096 tokens) and the next answers were fine. Formatting still raw in places
  ("median is 7.0000", "877.463 kilometers").

### 2026-12-05 — Python tool on the Xiaomi with E2B (both platforms changed)
- **Fixed in the app:**
  - `run_python{code: "…"}` whose code holds unescaped quotes (`plt.title("Sine")`) lost its
    code ("'code' parameter missing"). New `looseCode` fallback takes the code verbatim; when
    the code has real line breaks, a Python `"\n"` literal is kept as written.
  - `run_python_code`, `python`, `run_code`, `execute_python` now resolve to `run_python`.
  - Android `PythonTools.extractCode` undid `\n` before `\\`, breaking `"\n"` literals; it now
    parses JSON (with a left-to-right fallback).
  - A Python error now carries a hint: fix the code and call `run_python` again, don't guess.
- **Verified on the Xiaomi (E2B):** bar chart, factorial, `1/0` (when it calls the tool), numpy
  (code ran and gave 12.315…).
- **Auto-run of python blocks (both platforms):** when the user asks for a Python result and
  the first reply has no tool call but a ```python block, the app runs that block as
  `run_python` and the model answers from the real output. Skipped for "how do I / show me /
  explain / example / write a function" questions. Verified on the Xiaomi: pandas now
  answers 55 from real output (it had faked 75 and 564).
- **More parser forms:** `call:tool_call>run_python{…}` prefix junk; tool aliases inside the
  shorthand forms (`run_python_code>…`); `\n` typed as two characters in `run_python>code`
  outside string literals (`unescapeOutsideStrings`; unit-tested, not yet seen on device).
- **Retry hint works:** factorial of 20 succeeded on the 4th attempt after three Python errors.
- **Still failing, model behaviour:** before auto-run, E2B wrote a ```python block plus a made-up
  "Output" instead of calling the tool (pandas sum given as 75 and 564; the answer is 55);
  writes broken matplotlib code (`plt.タイトル`, `plt.grid_bar`) and after the error prints
  code rather than retrying, hint or not; copied 12.315 back as "2.3.155316140744".

### 2026-12-05 — Android device run (Xiaomi 24030PN60G, E4B)

- **Router corpus on device** (`RouterOnDeviceCorpusTest`, with the recency-cue gate):
  54 cases, 0 labeled regressions, known misses converted 11/15; embed median 9 ms.
  Closes the Android re-run owed since 2026-12-03.
- **13 chat prompts via deep link, E4B:** all correct — capital of France/Japan/Italy
  with no tool; sunset 16:36 from the phone's location; battery; flashlight; bar chart;
  mean/median; Python factorial; Paris–Berlin 877 km (native `<|"|>` call parsed);
  SMS and map replied directly with no second model call. sympy and the runaway loop
  were answered without a tool (E4B declined to run `while True: pass` and a 3-billion
  loop), so the Python time limit is verified on iOS only. E4B got the closed-form sum
  wrong (said 13.5×10¹⁸; it is 4.5×10¹⁸) — model weakness.
- **E2B on the Xiaomi (GPU), 10 prompts:** 5 tool calls failed to parse — the model wrote
  `toggle_torch={…}`, `send_sms,{…}`, `run_python>code`, `{…}<tool_call|>` with mixed
  tags, and two calls in one reply. Both parsers now accept all of these
  (`parseShorthand`, `firstJsonObject`; same rules on iOS and Android). Retest on the
  Xiaomi: flashlight, sympy (x = 2, 3), SMS, sunset, capitals all right; distance failed on
  garbage the model wrote (`"lon2":13. Berlin`), not recoverable.
- **Found:** after a chart run failed, the next Python run returned that stale figure
  (`print(math.factorial(20))` → "Python-generated plot") and the model invented a number.
  `runner.py` (both) now closes all figures before each run. The bar-chart failure itself
  isn't reproducible on the Mac; Android now logs tool errors in full to find it.

### 2026-12-05 — Shorter tool prompt (both platforms)

- **Tool prompt cut from 8,292 to ~2,900 chars** (~2,370 → ~830 tokens est., of E2B's
  4,096): one line per tool (name — use — example args), shorter header, identical
  on iOS and Android. edit_image's ~2,000 chars of Pillow recipes now go to the model
  only when an edit fails (`pillowHints` / `PILLOW_HINTS`).
- With the short prompt the model wrote Gemma's native `call:name{…}` with no tags;
  both parsers now accept that, and repair keys missing a quote (`labels":`, `"lon1:`).
  The prompt now asks for the tagged JSON form.
- `runner.py` (both): a final bare expression's value is returned, like the Python
  prompt (`solve(...)` with no print() used to give "no output").
- **iPhone, 14-prompt run across 12 tools + 2 general questions:** correct tool every
  time, no tool for "capital of France/Japan". 12 of 14 fully right before the
  last two fixes (distance: malformed key; sympy: no print). Chat memory cleared
  once in 14 turns (was every 2–3 tool turns). Model weakness, not fixed: it echoed
  the moon-phase JSON as its answer.
- Retest on the iPhone: sympy now answered (x = 2, 3); moon phase answered in a
  sentence this time. Distance found one more bug: iOS didn't convert Gemma's
  `<|"|>…<|"|>` string markers (Android did) and passed `|>distance<|` to the tool —
  fixed (`AgentLoop.convertNativeStrings`). Verified: Paris–Berlin 877 km, London→New
  York bearing 288° (WNW).

### 2026-12-05 — Python tool testing on the iPhone; stuck chat when model memory fills

Ran 8 `run_python` prompts on the iPhone (E2B, 4096-token context).

- **Found:** after 3–4 Python turns the iOS conversation filled its context, and every
  later reply came back empty — even "What is the capital of France?" — with nothing
  shown to the user. (Android replays history into a new conversation per call, so it
  doesn't get stuck this way.)
- **Fixed (iOS):** `ChatMemory` estimates how full the chat is (chars ÷ 3.5); near the
  limit, or after an empty reply, the app clears the model's memory (system prompt +
  the new question), retries, and adds a note to the reply. A reply is never blank.
  Verified: the 8-prompt rerun cleared memory three times and every reply was answered.
- **Fixed (both):** `runner.py` stops user code after 40 s (`CodeTimeLimit`, raised in
  the running thread) — before, `while True: pass` kept a core busy after the tool's
  45 s limit and the next reply took 25 s instead of 9 s. Verified on the iPhone:
  the loop was stopped at 40 s with a clear error, and the next answer took 8 s again.
- **Results:** sympy, numpy, pandas (sum of squares 55), matplotlib plot, `1/0`
  explanation — all correct. Model weaknesses, not fixed: it reformatted 2^100 with
  wrong commas; it read the title of example.com as "<html>"; once it wrote a malformed
  `run_python_code>` call and ran out of output tokens.
- The system prompt alone is 8,292 chars (~2,370 tokens est.) — over half of E2B's
  4,096-token context.
- Each Python turn uses roughly a quarter of E2B's context (system prompt with 18 tools
  + code + output), so memory clears about every 2–3 tool turns. Trimming the tool list
  in the system prompt would stretch that.

### 2026-12-04 — Reply loops, map/SMS replies, sun times from the phone's location

From an iPhone retest. All mirrored iOS + Android unless noted; unit tests green
(iOS 65/65, Android all suites), installed on the iPhone.

- **"and the and the…" loop:** after `show_map` the follow-up model call ran 82 s
  while the app was behind Maps and the reply looped. Replies are now cut at the
  first copy of a phrase repeated back to back (≥4 times over ≥8 words, or a 5+
  word phrase 3 times) — `AgentLoop.trimRepetition`; Android also stops the
  stream as soon as a loop appears.
- **Map and SMS reply directly:** `ToolDefinition.replyWhenDone` — a tool that
  opens another app answers with a fixed line instead of a second model call.
  Verified on the iPhone: SMS turn took 2 s ("Opened Messages with your text —
  tap Send to send it.", recipient and `&`/`+` text correct).
- **Sun/dawn tools use the phone's location** when the model gives no or 0,0
  coordinates (it passed 0,0 before); negative day length fixed. Verified on the
  iPhone: "When is sunset today?" → 16:36, day length 558 min (Iowa).
- **iOS parser accepts shorthand tool calls** (bare `show_map`, `call:show_map`,
  `name{…}`), as Android already did — "Show me where I am on a map" failed to
  parse in the retest. Raw text is now logged on a parse failure. Verified on the iPhone: Maps opened at
  the phone's location, reply "Opened Maps at your current location." with no
  follow-up model call.
- **iOS debug log records each final reply** (first 160 chars), so problems like
  the earlier silent SMS turn are visible.

### 2026-12-03 — Router false-cloud on factual questions; cloud fallback; SMS encoding

Reported from the iPhone: plain questions ("What is the capital of England?") went to the
cloud tier and then timed out. Three fixes, mirrored iOS + Android:

- **Router:** Needle's `mentionsCurrentEvents` fired on factual questions (capital of
  England 0.217, "When did World War II end?" 0.256, vs the 0.175 threshold) — and flipped
  on a trailing "?". A threshold alone can't fix that (real news questions score as low as
  0.208), so the router now has a structural guard, `RouterFactExtractor.mergeSemantic`
  (the one merge used by `RouterService` and both device tests):
  - **current events needs a time word.** The semantic fact only stands if the prompt has a
    recency cue (`hasRecencyCue`: today, yesterday, latest, this morning, recently, now, …
    whole words only, plus Spanish/French/German). No time word → answered on-device,
    whatever the score.
  - **sensitive domain is keyword OR semantic**, semantic threshold 0.2 → 0.25: "How do I
    update my iPhone?" scored 0.234; "side effects of melatonin" (0.213) is caught by its
    keyword.
  - Thresholds in bundled exemplar config **v2** (byte-identical on both platforms, so a
    Remote Config v1 can't override): current events **0.24**, sensitive **0.25**. 0.24 sits
    between the highest everyday cue-bearing question ("Give me a good workout for today"
    0.196) and the lowest unambiguous news one ("Who won the game yesterday?" 0.295).
  - Corpus +20 must-stay-local cases (`fact-01..14`, `tool-01..03`, `cue-01..03`, the last
    three carry a time word but are everyday questions) → 54 cases, 16 holdout.
  - **iPhone device run: 54 cases, 0 regressions, known_miss 11/15 (tuning 8/11)** — ce-02
    "What's the latest with the election?" (0.208) and ce-05 "…tariffs this morning?"
    (0.213) are answered on-device (were 13/15 at 34 cases). Device tests print a `SCORE`
    line per case (`ExemplarScorer.maxScores`, `NeedleEmbedder.semanticScores`).
    **Android device re-run still owed** (phone not attached).
- **Cloud fallback:** a router-chosen cloud turn that fails (no Gemini key, HTTP error,
  network stall) now answers on-device instead of showing an error; the bubble's routing
  reason says why. Stall timeout for routed turns 60 s → 15 s (idle timeout, not total).
  An explicit "Retry with cloud" still shows the cloud's error.
- **SMS (`send_sms`):** iOS encoded the body with `.urlQueryAllowed`, so `&`, `+`, `?`, `=`
  cut off or garbled the message — now strict RFC 3986 encoding (`SmsURL.swift`, unit
  tested). Android parsed tool args with a regex that stopped at the first escaped quote —
  now a real JSON parse (`HardwareTools.parseSmsArgs`, unit tested) and `Uri.fromParts`.
  The original SMS failure itself wasn't in any reachable log, so this fixes the known bug,
  not necessarily what was seen.
- **Tool instructions (follow-up, same day):** the tool block never said when *not* to use a
  tool, and on the iPhone "The capital of France" / "Capital of New York" triggered tool
  calls (the second one's follow-up model call never returned — app relaunched 2 min later).
  Both platforms' tool block now says to answer general knowledge directly and use tools only
  for live device data, phone actions or exact computation. iPhone re-test (deep links): three
  capital questions → no tool call, ~1 s each; "What is my battery level?" → `get_battery`.
  iOS now writes each tool call (name, args) and result to the app debug log.
- **Device test-suite follow-ups (2026-12-04):** a 10-prompt iPhone run found (a) the
  long_conversation rule (> 20) counted every message (system prompt, replies, tool results),
  so from about the 10th question everything routed to cloud — now counts user questions
  only (`RouterFactExtractor.userTurns`, both platforms); (b) `show_map` waited 66 min on an
  unanswered location-permission prompt — every tool now has a 45 s limit (iOS
  `ToolDefinition.executeWithTimeout`, Android `TOOL_TIMEOUT_MS`) and iOS location requests
  30 s, with no leaked continuations; (c) the model replies with nothing after
  `toggle_torch` — the tool's own result is shown instead of a blank bubble. Also seen: the
  Gemini cloud tier failed on every call from the phone (15 s timeouts, one HTTP 503); the
  fallback answered on-device each time.
- **Verified:** iOS `AIiOSTests` 59/59 (incl. parity both ways), Android 42/42 JVM tests,
  `assembleDebug` + androidTest APK build; new iOS build installed on the iPhone. **Not yet
  verified on a device:** the fallback and SMS fixes (needs a real prompt on the phone).

### 2026-12-03 — Android on-device corpus test: run on hardware

`RouterOnDeviceCorpusTest` on the Xiaomi `24030PN60G` (`aurora_eea`, API 36), real Needle
engine: **34 cases, 0 labeled regressions; known_miss 13/15 converted (tuning 9/11, holdout
4/4)** — same 13 cases as the iPhone run; **embed latency min 5 / median 10 / max 167 ms**
(iPhone 15 Pro: median 20 ms). Xiaomi blocks USB installs (`INSTALL_FAILED_USER_RESTRICTED`)
until Developer options → *Install via USB* is on, and each install still needs an on-phone
tap within ~10 s — see docs/DEVICE_TESTING.md.

### 2026-12-03 — Sign-in optional on mobile ("Continue without an account")

On branch `feat/tier-resolver`, mirrored iOS + Android.

- **Sign-in screen** gains "Continue without an account"; the choice persists
  (`AuthService.localOnly`), so the app opens straight to the main UI. **Profile tab** in that
  mode shows the on-device impact stats and a "Sign In or Create Account" button. Signing in
  or creating an account leaves the mode; signing out returns to the sign-in screen.
- **Model downloads no longer need an account:** mobile now builds the direct public CDN URL
  like desktop (`B2Service.{swift,kt}`) instead of calling the sign-in-only Firebase Function
  — closes INFRASTRUCTURE.md's "migrate mobile to the direct pattern" item. Both downloaders
  refuse `text/html` responses so a CDN login page can't be saved as a model.
- **CDN Cloudflare Access gate removed (2026-12-03, by the user in Zero Trust).**
  `cdn.ecoinference.ai` now serves models anonymously: E2B/E4B `.litertlm` → 200,
  `binary/octet-stream`, full sizes; first/last 16 MB SHA-256 match the B2 origin; ~14 MB/s
  from this Mac. Unblocks mobile no-account downloads and desktop downloads.
- **Also fixed:** the `AIiOSDeviceTests` shared scheme (`9441425`) had stopped Xcode
  auto-creating the `AIiOS` scheme — `AIiOS` and `AIiOSTests` are now shared schemes too.
- **Verified:** iOS app builds (device); `AIiOSTests` 53/53; Android `assembleDebug` + 36/36
  JVM tests. **iPhone (15 Pro, iOS 27.2), confirmed by the user:** "Continue without an
  account" then a full in-app E2B download from the CDN worked with no account.
  **Not yet verified on Android hardware** (no phone attached).

### 2026-12-03 — Needle 3 on a real iPhone: first iOS device run + on-device corpus test

On branch `feat/tier-resolver`. First time the iOS app ran on hardware (iPhone 15 Pro,
iOS 27.2), and the iOS mirror of Android's on-device corpus test.

- **Engine on device:** `engine ready, dim=3072` ~0.3 s after launch; `exemplar config v1
  applied: 42 vectors` ~0.55 s later — matches the Xiaomi run.
- **`AIiOSDeviceTests`** (new target, hosted in the app — `RouterOnDeviceCorpusTests.swift`,
  corpus bundled as a resource) — same corpus, same v2 rules, same metrics as Android's
  `RouterOnDeviceCorpusTest`. Result: **0 labeled regressions; 13/15 known_miss converted
  (tuning split 9/11, so holdout 4/4); embed latency min 15.9 / median 20.0 / max 221.1 ms**
  (max is likely first-call warm-up). Matches the Mac-side 13/15 GO record on hardware.
  Existing `AIiOSTests` unchanged: 53/53 green on the iOS 27.2 simulator.
- **Signing:** this Mac's Xcode account currently has only a Personal Team, not `65P94N4JDC`
  — the run used `DEVELOPMENT_TEAM=<personal> EI_BUNDLE_ID_SUFFIX=.personal` (new, empty by
  default; see DEVICE_TESTING.md). Fix the account before a release build.
- **Still owed:** real-device network-silence check (both platforms); the Android on-device
  run.

### 2026-10-21 — three-tier routing: TierResolver + rules v3 + three-tier corpus (pure code, both platforms green)

First code increment of the three-tier design ([docs/ROUTING_THREE_TIER.md](docs/ROUTING_THREE_TIER.md)
§8 step 2), on branch `feat/tier-resolver`. Pure code only — no UI, no service wiring, nothing
consumes it yet; `RuleEngine` is untouched (decisions were always opaque strings).

- **`TierResolver.{kt,swift}`** — pure, mirrored: pin → lowest capable candidate ≥ minTier,
  ≤ ceiling → cloud gated per D4 (automatic only when the rules asked; otherwise an OFFER with
  a degraded fallback; `offerAllCloud` setting makes every cloud send an offer). Capability
  upgrades to self-hosted are plain sends (still user-owned hardware, D3). No candidates →
  degrade to the most private usable tier with a visible reason. `reachable: unknown` never
  blocks. Needs derived from facts: `hasImage`→vision, `mentionsCurrentEvents`→web,
  `estimatedTokens = wordCount + conversationTurns*100` (v1 approximation, mirrored, pinned
  by fixtures). Reason strings are part of the cross-platform contract.
- **`default_router_rules_v3.json`** (byte-identical both platforms, enforced by a test):
  version 3, decisions in `on_device|self_hosted|cloud`; size rules → `self_hosted`;
  `sensitive_domain` → `self_hosted` (D3); `current_events` → `on_device` + resolver picks
  the cheapest web-capable tier; `image_unsupported_locally` removed (§3.3 — capability, not
  a rule). Not yet read by `RouterService` (old `router_rules` untouched — §6 rollout).
- **Shared fixtures `tests/router/resolver_cases.json`** (14 cases incl. D3-server-down,
  ceiling-degrade, pin-skips-capabilities, context-limit upgrade) run by both
  `TierResolverTest.kt` (JVM) and `TierResolverTests.swift` (AIiOSTests) — any divergence in
  resolution OR reason strings fails a suite. Android 18/18 green; iOS `** TEST SUCCEEDED **`.
- **Corpus went three-tier (34 cases).** All 30 originals labelled with
  `(expect_min_tier, expect_tier)` — sensitive-domain labels follow D3; `image_unsupported`
  cases now exercise the resolver's vision matching. Four new `av-*` cases exercise the
  availability/policy matrix end-to-end (absent tier ⇒ offer, D3 server-down ⇒ offer,
  no-web ⇒ offer, pin). Both harnesses gained the full v3 pipeline (rules v3 → RuleEngine →
  TierResolver), hard-fail on labelled cases, a datacenter-avoidance metric line, and a
  second parity dump `decisions-v3-*.txt` over `(minTier, action, tier, fallback)` tuples.
  Android 21/21 green; iOS `** TEST SUCCEEDED **`; v2 + v3 parity pass in both directions.
  Keyword-only baseline on v3: 19/19 labelled, 0/15 known_miss converted (the embedder is
  unavailable in test targets — conversion becomes measurable once a harness can run Needle).
  Schema documented in ROUTING_THREE_TIER.md §6.
- **Machine notes (not repo changes):** Homebrew dropped python3.10 (EOL) so Chaquopy's
  buildPython broke — fixed with `uv python install 3.10` + its bin dir on PATH. Xcode's
  CoreSimulator went stale after an update — `xcodebuild -runFirstLaunch` fixed it. Gradle
  runs on brew openjdk@21 (Studio's JBR is Java 25, Gradle 8.9 won't start on it).

### 2026-09-20 — Needle 3 embedder router: harness green, integration built (`cfebff3`)

Yesterday's design ([docs/ROUTING.md](docs/ROUTING.md)) became working code in one session —
committed as `cfebff3` (author `EcoInference <info@ecoinference.ai>`) and pushed to
`origin/main`. The build session's shell guard blocked git in this directory, so the commit
was made by hand; this line was corrected in a small follow-up commit.

- **Routing test harness (§2) built and green both platforms.** Shared 30-case corpus
  (`tests/router/corpus.jsonl`), Android JVM runner, iOS mirror in the standalone AIiOSTests
  target, cross-platform parity test passing in both directions (decision dumps identical).
  Keyword baseline measured: 0 false-local, 0 false-cloud, 1/15 known_miss converted.
- **Needle 3 adopted as embedder (§4) — GO on measurements.** 13/15 known_miss converted
  offline with 0 labeled regressions (vs 1/15 for keywords); Mac telemetry probe clean
  (strings + lsof, all four platform artifacts); 3072-dim, 8–11 ms/text on M-series.
  Caveats recorded in ROUTING.md §4: tuned on the full corpus (holdout owed), deep/crea
  thresholds degenerate, Lenovo latency unmeasured, real-device telemetry gate owed.
- **Integration wired on both platforms, mirrored.** `fetch_needle.sh` (repo root) vendors
  engines + 35 MB weights from HF `Cactus-Compute/needle3` — never committed, same policy as
  `AIiOS/Frameworks/`; after cloning, run it before building the apps. `NeedleBridge.{h,m}` /
  `needle_jni.c` + CMake wrap the C API (x86_64 emulator builds get a stub);
  `NeedleEmbedder.{swift,kt}` + `ExemplarScorer.{swift,kt}` (unit-tested both platforms) fail
  open to keyword facts on any unavailability; `RouterService.decide()` merges semantic facts;
  new Remote Config key `router_exemplars` version-gated alongside `router_rules`; bundled
  `default_router_exemplars.json` byte-identical on both platforms.
- **Build-verified:** Android `assembleDebug` BUILD SUCCESSFUL (arm64 JNI 1.75 MB with the
  real engine linked, verified via llvm-nm; x86_64 stub 4.6 KB); 15/15 Android router JVM
  tests green. iOS app target `** BUILD SUCCEEDED **` (device, unsigned CLI build) with the
  engine linked and weights + config bundled — which also closes the long-standing
  "iOS not compile-verified" gap and found the Python-stdlib script phase's real failure
  cause (empty codesign identity; workaround in FUTURE_ENHANCEMENTS). iOS tests: all green
  including 5 new scorer tests and corpus parity.
- NOTICE updated (Apache 2.0 attribution); ROUTING.md §4 rewritten as adopted-with-status;
  FUTURE_ENHANCEMENTS "Next up" now = corpus growth, Gemini-judge labels, device gates.

### 2026-09-19 — routing design recorded (nothing built)

Discussed replacing the router's keyword matching with a small on-device model. Outcome is a
design, not code: [docs/ROUTING.md](docs/ROUTING.md). Three things worth knowing without
reading it — the router has **no tests** and its iOS/Android parity is guaranteed only by a
code comment; **live tunability via Remote Config is its best property**, so a replacement that
trades that for accuracy is probably a bad trade; and Cactus Needle, the model evaluated, ships
with **telemetry on by default**, which gates any adoption for a product claiming nothing leaves
the device.

### Recently completed (2026-08-21) — published; website moved to the org

**The repo is public.** `github.com/ecoinference/ecoinference-local` — MIT, fork-only,
3.0 MB, 13 topics. Issues off; a workflow closes pull requests with a pointer to FORKING.md.

- **GitHub was not detecting the license.** It reported `NOASSERTION`, because a NOTE about
  the model terms had been appended after the MIT text and GitHub's detector needs a close
  match to a known license. That costs the license badge and excludes the repo from
  `license:mit` search filters — it reads as all-rights-reserved to anyone scanning, which
  works directly against a repo whose whole point is being forked. `LICENSE` is now pure MIT
  and the API reports `MIT`. The caveat it carried was already stated more fully in the README
  table and NOTICE.
- **American spelling swept through** (`0ec01d1`) — 99 lines over 26 files. Three things were
  left alone deliberately, because "correcting" them would make the text wrong: the
  `CANCELLED: Session is cancelled during prefill` native log string, and PocketPal's
  `DownloadCancelledError` / `cancelledModelIds` identifiers cited in PRIOR_ART.
  **The sweep introduced a real bug, caught by reading the diff rather than trusting the
  script:** `RouterFactExtractor`'s keyword list carried `"analyze", "analyse"` deliberately so
  it matches either spelling, and the replacement collapsed them into a duplicate. Restored on
  both platforms. Android `BUILD SUCCESSFUL`; **iOS was not compile-verified** — see
  FUTURE_ENHANCEMENTS.
- **Global git identity fixed.** The machine's global config was still a personal Gmail
  address, so any repo without a local override would reproduce the leak that took a full
  history rewrite to remove here. Global is now a GitHub noreply address; the three
  EcoInference repos keep their `info@ecoinference.ai` local override.

### The website moved to the org

`ecoinference.ai`'s source now lives at **`github.com/ecoinference/ei-website`** (private —
it is a marketing site, not something anyone needs to fork). All 23 commits re-authored to
`info@ecoinference.ai`. The old `wildwaysmark/ei-website` is superseded and has been made
private.

Three things that move required beyond a push, each recorded because they are the kind of
thing that silently breaks:

1. **`src/admin/config.yml` named the old repo as the Decap CMS backend.** The CMS would have
   broken the moment the repo moved. It now points at the org — and needs a sign-in with org
   access.
2. **The repo had been unable to commit since 2026-08-01.** Three zero-byte lock files
   (`index.lock`, `HEAD.lock`, `objects/maintenance.lock`) from a crashed git process, all
   stamped 22:00 that day. Work had not been "in progress" — it was blocked, silently, for
   three weeks. Removing them released a fourth white paper that had never been pushed, a
   favicon, an About portrait the page was already referencing (so that image was broken
   live), and a correction of "97,000 average US homes" to 36,000 — a 2.7x arithmetic error
   that was published the whole time.
3. **`scripts/preview.sh` hardcoded one machine's absolute path**; it now resolves its own
   location.

**The open-source announcement is live** on the homepage, and ™ markings are applied to the
nav brand site-wide plus the first body use — verified against the deployed site: HTTP 200,
2 marks on the homepage, 1 on every other page, all 10 links resolving, the corrected figure
in place, and the previously-broken portrait now serving.

### Recently completed (2026-08-20) — history rewritten for public release

- **Repo renamed `gemma4-pilot` → `ecoinference-local`**, published at
  `github.com/ecoinference/ecoinference-local`. The old name undersold it: "pilot" reads as an
  abandoned experiment, and "gemma4" pins it to one model family when desktop already runs Qwen
  and Llama. The new name pairs with **EcoInference Remote** — local runs on your device,
  remote calls an API — so the split is obvious to anyone browsing the org. See
  [docs/RELATED_PROJECTS.md](docs/RELATED_PROJECTS.md).
  *(The `gemma4-pilot-*` names below are on-disk backup filenames from before the rename, not
  repo references.)*

- **All 256 commits re-authored to `EcoInference <info@ecoinference.ai>`.** 208 of them
  carried a personal Gmail address, which would have become public with the repo. The
  repo-local git config was already correct; the history predated it. Commit *messages* were
  scrubbed too — they referenced a personal dynamic-DNS home-server hostname and a personal
  GitHub account.
- **~150 MB of vendored binaries purged from every commit**: `AIiOS/Frameworks/` (plus dead
  `.xcframework.old/` duplicates), `AIiOS/litertlm_official_extract/`, the iOS `.tar.gz`
  archives, and `AIDesktop/resources/bin/`. 47 files removed, **zero source files touched** —
  verified by diffing the tracked-file list against a pre-rewrite backup bundle.

  | | Before | After |
  |---|---|---|
  | Pack size | 55.6 MB | **3.0 MB** |
  | Tracked in HEAD | 310.6 MB | **2.1 MB** |

  A 310 MB clone was working against the whole point of publishing this.
- **Found and fixed a false claim in the docs.** README and FORKING.md both said the iOS
  xcframeworks were "not tracked" and told forkers to run `download_frameworks.sh`. They
  *were* tracked — the `.gitignore` rules were added after the files had already been
  committed, and gitignore doesn't untrack anything. The claim is now true. `.gitignore` also
  gained the two paths it was missing, verified with `git add --dry-run`.
- **Binaries preserved locally** at `gemma4-pilot-BINARIES-20260820/` beside the repo, and a
  full pre-rewrite bundle at `gemma4-pilot-BACKUP-20260820-212859.bundle`. iOS frameworks are
  re-fetchable via `download_frameworks.sh`; desktop binaries are built or downloaded per
  `docs/DESKTOP.md`.
- **All 21 commit SHAs cited in the docs were remapped** to their post-rewrite equivalents and
  verified to resolve. (The one that doesn't is `571d0d5`, an upstream llama.cpp commit.)

> **If you are reading this on another machine:** the remote history was replaced. `git pull`
> will not work. Re-clone, or `git fetch origin && git reset --hard origin/main` — and check
> for uncommitted work first, because it will be lost.

### Recently completed (2026-08-20) — license changed to MIT, fork-only

- **Relicensed MPL 2.0 → MIT, and the project no longer accepts pull requests.** The goal
  changed: maximize the chance someone actually uses and forks this, rather than capture value
  from forks or build a contributor community. MIT asks one thing (keep the copyright notice)
  and requires nothing of the maintainer. No public release ever happened under MPL, so the
  change is clean — nothing was ever distributed under the old terms. Reasoning, and why
  Apache 2.0 and 0BSD were passed over, in
  [docs/LICENSING_RATIONALE.md](docs/LICENSING_RATIONALE.md).
- **The CLA blocker is gone** — one of the two remaining pre-publication items. A CLA exists
  only to preserve the ability to relicense later, which otherwise needs agreement from every
  past contributor. With no PRs, no third-party copyright ever enters the codebase, so the
  copyright holder keeps that right permanently with no paperwork. No legal review, no bot.
  **And the other supposed blocker turned out not to be one:** the two HuggingFace tokens
  flagged as unrevoked by the 2026-07-30 audit both return **401** from
  `huggingface.co/api/whoami-v2` — checked 2026-08-20. They are dead and authenticate nothing.
  The audit recorded them as live and nobody re-tested for three weeks; the token list masks
  the *last* four characters while the leak was recorded by its *first*, so they could not be
  matched by eye. **There are now no blockers to making the repo public.**
- **New [FORKING.md](FORKING.md)** — the practical guide that decides whether a fork succeeds:
  every value hardcoded to this deployment (Firebase config in 5 files, CDN/bucket names in 3,
  bundle and namespace identifiers), the per-platform setup traps, and a plain statement of why
  PRs are closed. `CONTRIBUTING.md` is now a short redirect to it.
- **Engineering content moved out of `CONTRIBUTING.md` into
  [docs/CODE_CONVENTIONS.md](docs/CODE_CONVENTIONS.md)** rather than being lost with the
  contribution process — parity rules, the Android theming convention, build-verification and
  regression-isolation discipline. A forker needs these more than a contributor would.
- Swept MPL/CLA references out of `README.md`, `NOTICE`, `TRADEMARK.md` and
  `FUTURE_ENHANCEMENTS.md`. No source file ever carried an MPL header, so there were none to
  strip.

### Recently completed (2026-08-20) — device guardrails and docs migration
- **Device-capability guardrails on Android, driven by real measurements on a Lenovo TB336FU
  tablet (7.6 GB RAM, Mali-G57 MC2).** Loading E4B there caused the screen to blank and other
  apps to be killed — the tablet was under genuine memory pressure, not faulting. E4B needs
  roughly 8 GB *usable*, which an 8 GB-class device doesn't have once the OS takes its share.
  Added `ModelInfo.minRamMb`, set E4B to 8000, and gated the Load button behind a warning
  dialog that reads total device RAM. **Deliberately a warning, not a hard block** — E4B does
  load and run there; it just does so by evicting the rest of the system, and someone testing
  on purpose should be allowed to. E4B's catalog description now says so plainly too.
- **CPU/GPU guidance corrected.** Same tablet, same model (E2B): **GPU held 2,589 MB PSS vs
  CPU's 753 MB** — the weights are copied into GPU memory rather than mapped from the file —
  and decode throughput was effectively identical (5.2 vs 5.1 chunks/s). GPU *did* reach first
  token sooner (29.7 s vs 47.9 s). The load dialog and Settings now steer an unsure user to
  CPU **on the memory argument only**. An earlier draft of this text claimed CPU is often
  faster; that contradicted our own 2026-07-23 benchmark and was wrong — corrected before
  shipping. Note this device is slow either way; the lever there is a smaller model, not
  backend choice.
- **Documentation migration — `docs/` created.** Durable engineering knowledge that had lived
  only in a local assistant memory store (~1,900 lines, machine-local, not portable) is now in
  the repo under `docs/` — ten files, indexed in [docs/README.md](docs/README.md). Beyond the
  engineering notes and device guide, a second pass added `CASE_STUDIES.md` (ten bugs written up
  as narratives, including the wrong turns), `DESKTOP.md` (Electron, the static `llama-server`
  build recipe, release process), `INFRASTRUCTURE.md` (B2/Cloudflare/DNS/Firebase and the IAM
  incident), `PRIOR_ART.md` (why the clients are separate native implementations; the PocketPal
  analysis) and `LICENSING_RATIONALE.md` (license reasoning, trademark strategy).
  Standing conventions that had lived only in memory are now in `CONTRIBUTING.md`.
  A third pass added `MODEL_EVALUATIONS.md` (Gemma 4 12B on LiteRT-LM measured at 0.61 tok/s
  and shelved; the MLX Swift shortlist), `RELATED_PROJECTS.md` (the boundary between this repo,
  EcoInference Remote, the website and the fine-tuning work — including the standing rule that
  Remote features are never back-ported here) and `ROADMAP_FINETUNING.md`. Build-verification
  and simulator coordinate-scale traps went into `DEVICE_TESTING.md`. **Deliberately not
  migrated:** personal working preferences and anything about the maintainer's own devices —
  see the note in `docs/README.md`.
  `FUTURE_ENHANCEMENTS.md` was rewritten — it had still described a Morse-code receiver for
  the Flutter version of the app, referencing `pubspec.yaml` and a `camera` plugin that no
  longer exist. Prior STATUS entries pointing at "local memory" now point at `docs/` instead.

### Recently completed (2026-08-10)
- **`use tool` was broken for anything location- or time-dependent — fixed (`68284d6`).** The
  Help screen's own moon-phase example failed. Four stacked bugs, the main one being that the
  location preamble was passed to the code-gen *prompt* but never prepended to the code that
  actually runs — so `user_latitude` and friends never existed at runtime, on both platforms.
  Both Inference Tests screens always prepended it correctly, which is why the Python tests
  passed while the feature was broken. Also: neither preamble bound `datetime` unaliased;
  Android's `user_timezone` was a string where the prompt (and iOS) promised a tzinfo; and the
  astral guidance had the wrong signature and no phase-name mapping — now derived from the
  bundled astral 3.2 source and verified across a full lunar cycle. Verified on device: the
  example returns the correct phase.
- **Generated Python now collapsed behind a "Show Python" toggle (`e9f3c4f`, Android).** The
  snippet used to run longer than the screen with the answer off-view. **Build-verified only —
  not yet eyeballed, and not yet ported to iOS.**

### Recently completed (2026-08-04)
- **Android light theme — fixed across five commits.** The app was built dark-first, so
  colors picked for dark surfaces were hardcoded throughout and light mode ranged from
  washed-out to fully invisible: text, section headers, cards, chat bubbles, dividers and
  brand-green icons. Added `ecoAccent` / `ecoBrand` helpers plus `DeepGreen` / `LightBorder`,
  and filled in the light scheme so it mirrors dark slot-for-slot. Dark mode is unchanged —
  regression-checked by screenshot. **The convention is now documented in
  [CONTRIBUTING.md](CONTRIBUTING.md)**, including the two cases where a hardcoded palette
  color is still correct (fills, and content on surfaces that are dark in both themes) —
  worth reading before touching colors, since a blanket find-and-replace breaks those.
- **Added `SECURITY.md`** — `CONTRIBUTING.md` had linked to it without it existing. Covers
  reporting plus where the real attack surface is (on-device execution of model-generated
  Python with network access, tool results as an injection vector, locally stored keys).

### Recently completed (2026-07-30, later) — open-sourcing prep
- **Licensed under MPL 2.0**, plus `CONTRIBUTING.md` (with CLA rationale) and `TRADEMARK.md`.
  *(Superseded 2026-08-20 — now MIT, fork-only. See the top of this file.)*
  MPL over Apache/GPL deliberately: file-level copyleft keeps changes to our files open
  without blocking commercial use, and unlike the GPL family it has no App Store conflict.
  Trademark — not the license — is what protects the project name. README now states plainly
  that the assembled app isn't uniformly MPL (Gemma weights carry their own use restrictions).
- **Repo audit ahead of going public.** Removed the dead `AIServer/` Flutter tree (archived
  separately), rewrote the stale README, and fixed a `.gitignore` whose paths had been wrong
  since an old directory rename — leaving `Local.xcconfig` and 91MB of vendored binaries
  unprotected. **Still open before publishing:** revoke two old HuggingFace tokens that
  remain in git history, and get the CLA legally reviewed plus a CLA bot wired up. *(The CLA
  item was dropped 2026-08-20 — fork-only means no CLA is needed.)* (Security
  rules — previously the biggest blocker — are done; see below.) Full list in
  [FUTURE_ENHANCEMENTS.md](FUTURE_ENHANCEMENTS.md).
- **Firestore + Storage security rules — written, committed and deployed (`731264b`).** They
  were console-only before, so unreviewable and unversioned, and they're the whole boundary
  protecting the project once its ID is public. Now in `firestore.rules` / `storage.rules`,
  declared in `firebase.json`, derived from what the clients actually do (default deny; only
  `users/{uid}` and `usernames/{username}` opened). Profiles are owner-only because they hold
  `phoneNumber`; `usernames/` allows signed-out reads because sign-up checks availability
  before the account exists; Storage now enforces the 4 MB / JPEG limits server-side rather
  than only in `StorageService`.
  **Deploying revealed that neither backend existed.** The CLI logged
  `Creating the new Firestore database (default)…` — the database had never been created, which
  is why `UserProfileService` was failing on every launch, silently. Storage's bucket likewise
  had to be provisioned. **So profile sync and avatar upload have never worked.** Both need a
  real end-to-end test. Note any account created before 2026-08-04 has an auth user but no
  `users/{uid}` document.
  CLI note: Storage has no `:rules` sub-target — use `--only firestore:rules` but plain
  `--only storage`.
- **Third-party licensing — all three resolved (`49f1935`, `c932a58`, `9d1c7fd`).** None was
  a blocker; each had looked worse than it was.
  **LiteRT-LM is Apache 2.0** — confirmed from the upstream LICENSE and the published Android
  POM — so binary redistribution is permitted. The real gap was attribution, now in
  [NOTICE](NOTICE) (upstream ships no NOTICE file of its own, so §4(d) doesn't apply).
  **QAIRT/Qualcomm isn't redistributed at all** — the ARM64 build ships one binary
  (`llama-server.exe`) and shells out to a user-installed `geniex` on PATH, which fetches the
  runtime from Qualcomm itself. That only becomes a constraint if anyone bundles GenieX or
  QAIRT into the installer — confirm rights with Qualcomm *before* starting that. The GenieX
  setup requirement is now documented in the README; without it the NPU models won't load.
  **Chaquopy is MIT** — open source since 12.0.1, no license key needed. It surfaced a wider
  gap though: both apps embed CPython plus ~10 Python packages (29 resolved distributions on
  iOS) that NOTICE didn't mention. All permissive, and the attribution requirement turns out
  to be met already — every bundled distribution ships its own license in its `.dist-info/`
  directory. NOTICE now records that rather than duplicating ~30 license texts that would go
  stale on every rebuild.

### Recently completed (2026-07-30) — tagged `v2.17-android-image-history-fix`
- **Android: fixed "Provided less images than expected" crash on the turn after any image
  turn.** Android rebuilds its whole conversation from scratch every local turn (unlike iOS's
  one persistent Conversation, which only ever sends the new uncommitted turn) — the local
  history builder was re-attaching a past turn's image bytes on every rebuild, which the
  engine (`maxNumImages=1`) doesn't handle the way a live turn's image does. Fix: only the
  current turn keeps its image; past turns keep the text, drop the bytes. iOS needed no
  change — confirmed unaffected by both code review and a live test. `05c20ca`.

### Recently completed (2026-07-29) — tagged `v2.16-json-leak-settings`
- **Tool-error JSON leak on Settings → Developer → Inference Tests screens — fixed, both
  platforms.** Same class of bug as the chat-bubble fix: `TestView.swift`'s and
  `PythonTestScreen.kt`'s `evaluate()` reused one raw string for both pass/fail detection
  (must stay raw — that's what's being tested) and for what's displayed. Fix: detection stays
  on the raw string; a separate humanized variant (`ToolResult.humanReadable()`) is used
  everywhere the result is actually rendered. Android also got iOS's existing "no model
  loaded" warning (disabled Run button + banner) — a misleading "12 failed" turned out to
  just mean no model was loaded.
- **Found a real, deep architectural limitation — partially mitigated, not fully fixed.**
  iOS's non-multimodal (text-only) `LiteRtLmEngine` session can only exist once per engine
  lifetime (SDK constraint) — `resetConversation()` can't give it a true fresh start, so the
  real native KV-cache keeps every "reset" turn's tokens forever. Enough independent
  conversations/tests on one loaded text-only model (e.g. E4B) eventually exhaust the real
  context ceiling and every `generate_content` call starts failing — confirmed via native log.
  Not test-only: this can hit real users hitting "New Chat" repeatedly. **Fixed**: broadened
  `ChatView.swift`'s existing auto-recovery (force-unload + reload) to also catch this
  error string, not just the multimodal one, so text-only models get the same safety net.
  **Attempted and reverted**: reloading the model before every Inference-Tests E2E test made
  things worse via a different failure (climbing resident memory across reload cycles,
  eventually failing even a freshly-recreated engine) — reverted to the original behavior.
  Confirmed via a force-kill + fresh relaunch that this is pure within-run accumulation, not
  leftover state from a prior run — identical 5 E2E failures every time regardless. Also
  found `chat()`'s `maxTokens` param (`LiteRtLmEngine.swift:866`) is dead code — never
  referenced in the function body, so tuning it does nothing; the real per-turn output cap is
  a hardcoded 2048 set once at `load()` time. **Decision: stop here, treat as a known/expected
  limitation** — a real fix means either touching the production-shared 2048 cap or only
  partially delaying the failure, and that trade-off wasn't worth chasing further today.
  Whether `unload()` genuinely leaks native memory needs Instruments/memory-graph profiling to
  answer; not diagnosable from source alone. Instead added a plain-language note under the
  Inference Tests summary bar, both platforms, shown whenever a test fails, so a partial-run
  failure doesn't read as a regression. **Verified 2026-07-29 from a clean device restart:
  full 27-test suite — 26 passed, 1 skipped, 0 failed.** Full writeup in
  [docs/ENGINEERING_NOTES.md §2](docs/ENGINEERING_NOTES.md).

### Recently completed (2026-07-28, later)
- **New Help tab, both platforms** — new bottom-nav tab explaining EcoInference's
  model-interaction features (automatic tool-calling, the `use tool` command, images,
  local/cloud routing + how to set up a free Gemini API key). Deliberately scoped to
  model-interaction only, not general app chrome (Settings/Models are self-explanatory UI).
  `use tool` examples are tappable cards that pre-fill the chat input via the existing
  deep-link mechanism. **Found and fixed a real pre-existing gap on Android**: its deep-link
  handling only ever switched tabs, never actually read `prefill`/`autoSend` — meaning
  `ecoinference://chat?message=...` had silently done nothing on Android since it was added.
  Also fixed on Android: text hardcoded to a fixed color instead of the theme-aware color the
  rest of the app uses (poor contrast in light mode), two missing experimental-API opt-ins,
  and a low-contrast link color — all found via live device testing, not just compiling clean.

### Recently completed (2026-07-28)
- **Tool-error JSON leaking into chat bubbles — fixed, both platforms.** Tool errors are
  `{"error":"..."}` JSON meant for the model, not the user — added `ToolResult.displayText`/
  `humanReadable()` to unwrap it into a clean "⚠️ <message>" line (Python tracebacks reduced to
  just their summary line). Verified with 6 deterministic unit tests, not just live spot checks.
  Turned out Android's production chat UI already discarded tool output entirely, so this
  specific leak was iOS-only in practice — the fix was still added to Android for parity.
- **`use tool <request>` command made to actually execute code, and ported to Android from
  scratch.** Previously iOS-only and non-functional — it only ever displayed model-generated
  Python as a read-only code block, never ran it (despite there being a working embedded Python
  interpreter already available via the same runner the automatic `run_python` tool uses). Now
  wired to actually execute, with real defensive hardening found through live debugging: fence-
  marker extraction fixed for both truncated-response and stray-marker cases; a genuine
  token-budget truncation issue traced to the model's fixed total prompt+response budget (tried
  raising E4B's ceiling 4096→8192, confirmed **unsafe** — the model loads fine but the first
  generation fails outright, meaning it exceeds what the `.litertlm` bundle was compiled to
  support; reverted to 4096); fixed by shrinking the prompt's own token cost and asking for
  compact, non-human-readable code instead (Python runs the same either way); added a 30s
  execution timeout and non-code/truncation detection so a bad generation never leaves the user
  stuck or executes obvious garbage. Full port to Android (`use tool`/`list tools` detection,
  compact prompt, execution, new "code"/"tool" message-bubble styles) worked on the first
  live-device attempt, since all the hard debugging happened on iOS first. Full writeup in
  [docs/ENGINEERING_NOTES.md §3](docs/ENGINEERING_NOTES.md).

### Recently completed (2026-07-27)
- **About section on Settings screen, both platforms** — replaces iOS's bare version-only row
  and Android's hardcoded static footer with a real About block (🌿, name, tagline, dynamic
  version, LiteRT-LM attribution), matching desktop's existing About screen.
- **"Try with Cloud" was dropping the attached image, both platforms** — `retryWithCloud()`
  never actually had the image available to re-send (iOS hardcoded `image: nil`; Android read
  a field that was only ever populated on the user bubble, never the assistant one despite a
  comment claiming it worked). Fixed by storing the source image on the assistant message at
  creation time.
- **Local vision + a custom text question made the model deny having an image, both
  platforms** — confirmed via native engine logs that the image genuinely reached the vision
  encoder and prefill completed; the model's own generation just didn't ground on it for
  specific questions (worked fine for the generic auto-filled "Describe this image." prompt).
  Root cause: the tool-calling system prompt primes the model to look for a tool for
  specialized questions. Fix: append an explicit "you already have vision, no tool needed"
  nudge to the outgoing inference text (not the displayed bubble) when an image accompanies
  custom text. Confirmed working live on iPhone 15 Pro and a Xiaomi 24030PN60G (both correctly
  identified a bird from a photo + "What bird is this").

- **Stop button — a chain of five confirmed bugs, both platforms, all fixed and live-device
  verified.** What started as "Stop doesn't seem to work" uncovered: (1) Android had a real
  native SIGSEGV crash — cancelling the coroutine closed the native `Conversation` while a
  background thread was still decoding on it; fixed via the SDK's `Conversation.cancelProcess()`
  called before teardown. (2) iOS Stop button UX — changed to an icon, added immediate
  "Stopping…" feedback instead of looking unresponsive during the real multi-second delay before
  the blocking native call returns. (3) iOS: cancelling mid-prefill was found to genuinely
  corrupt the speculative-decoding "drafter" model state (confirmed via native log — a
  subsequent turn failed with a real XNNPACK tensor-allocation error) even though the
  cancellation itself completes cleanly — reverted an initial "skip the safety unload for
  user-requested stops" change, always force-unload now, but auto-reload the same model right
  after so it's transparent rather than stranding. Android has no equivalent risk (doesn't use
  speculative decoding at all) so this wasn't ported there. (4) iOS: found a real stuck-keyboard
  trap with no way out except force-quit, when the model auto-unloaded mid-chat — added an
  explicit "Done" button plus auto-dismiss on unload; ported a defense-in-depth version to
  Android. (5) Android: a canceled turn's image-bearing user message was still being replayed
  as dangling history on the next send (no paired assistant reply), causing a native
  "Provided less images than expected in the prompt" error — fixed by dropping the whole
  canceled (user, assistant) pair from history, not just the empty assistant half. Full
  writeup in [docs/ENGINEERING_NOTES.md §2](docs/ENGINEERING_NOTES.md).

### Recently completed (2026-07-24)
- Delete confirmation dialog on Models screen, both platforms (`e191d78`).
- Storage pre-flight check before starting a model download, both platforms — throws a clear
  "needs ~X MB, only Y MB free" error instead of failing mid-download (`7c56a63`).
- Budget-exhausted forced-final turn in `AgentLoop`, both platforms — when the tool-call
  iteration cap is hit, injects a "answer now using only what you have" nudge and forces one
  final no-tools turn, instead of just breaking the loop (`7c56a63`).
- Download speed + ETA shown in Models screen UI, both platforms (`74736ea`).
- Tool-result security hardening: `wrapUntrusted()` (nonce-delimited markers around tool
  results, defends against indirect prompt injection via e.g. `run_python`'s network access)
  and `truncateToolResult()` (6000-char cap), both platforms (`74736ea`, plus earlier
  `run_python` findings).
- First-ever test coverage on either platform: iOS `AIiOSTests` (standalone target, no host
  app), Android `src/test/kotlin` JUnit source set. Both cover `AgentLoop` tool-call parsing,
  `wrapUntrusted`, `truncateToolResult` (`74736ea`).
- iPad blank-screen bug fixed (`UITextEffectsWindow` system overlay was getting the same
  opaque-background treatment as app windows) (`10937e1`).
- iOS model-download timeout + tool-call parse fallback fixes (`dd10016`).
- Android `minSdk` bumped 26 → 30 — `.litertlm` models require API 30+; a Galaxy S9 (Android
  10/API 29) was confirmed to hard-fail loading the native `libLiteRtLm.so` (`d68d2af`).
  S9-class hardware is now explicitly out of scope.

### Deferred / not started
- Mobile model downloads still go through the presigned-URL Firebase Function round-trip, not
  the direct public-CDN pattern desktop now uses. Not broken, just the older/costlier path.
- Sharing prompts / friending — future feature, no design yet.
- **MLX Swift explored as a possible fix for iOS's disabled E4B vision — deferred, not
  started.** MLX (Apple's on-device ML framework, Metal-native) could potentially run vision
  on `gemma-4-e4b-it-4bit` (5.18 GB on `mlx-community`) where LiteRT-LM currently can't
  (SigLIP ops not XNNPack-delegatable). Target device discussed: iPad Pro M5, 16GB. No
  prototype built yet — explicit "hold off, return to later." See
  [FUTURE_ENHANCEMENTS.md](FUTURE_ENHANCEMENTS.md).

---

## Desktop (Electron)

### Recently completed
- **Offline use after first login — fixed, NEEDS VERIFYING ON WINDOWS (`f21c03a`).** Reported
  as "doesn't function without internet; seems to require Firebase auth every time". Root
  cause: the packaged app loads its renderer via `loadFile()`, so the origin is `file://`, and
  `getAuth()` silently falls back to **in-memory** persistence when it can't confirm a storage
  backend — throwing the session away on every quit. Online that's just an annoyance; offline
  it's fatal, since signing in needs the network. `npm run dev` hid it entirely (http:// from
  Vite persists fine). Fixed by calling `initializeAuth()` with an explicit persistence chain.
  **Build-verified only — could not be reproduced from macOS.** Please test on the Windows
  machine: sign in online, quit, disconnect, relaunch — you should land straight in the app.
- **Qwen3-VL-4B-Instruct added to the model catalog (Windows ARM64, `e49bb59`)** — second
  GenieX/NPU model alongside the existing Qwen3-8B, confirmed working via the same backend
  architecture (Snapdragon X2 chip) with zero changes needed to `AppContext`/`ModelsScreen`.
  Also wires up real image-attach support in `ChatScreen.tsx`, gated on a new
  `supportsImageInput` flag, so the VL model's vision capability is actually usable rather
  than just advertised in the catalog.
- Full flow verified end-to-end through the real public CDN on macOS: sign in → download →
  load → chat, both `npm run dev` and the packaged `.app`.
- App distribution live: `electron-updater` + `releases.ecoinference.ai`.
- Static, dependency-free `llama-server` (arm64) built from source and bundled into the
  packaged macOS app.
- Windows: Snapdragon NPU / CUDA / Vulkan GPU support work merged (done on the Windows
  machines — see machine-role note above).

### Deferred / not started
- Windows build: tooling is wired (`package:win` runs `electron-vite build` first) but the
  packaged `.exe` has not been verified end-to-end the way macOS was — needs a real run on
  one of the Windows machines with a bundled `llama-server.exe`.
- x64 (Intel) `llama-server` cross-compile — macOS build is arm64-only right now.
- Code signing (macOS notarization + Windows Authenticode) — deferred until the app is more
  stable; without it, `electron-updater` can detect/download updates but installs may be
  Gatekeeper-blocked.
- Vision support for Gemma 4 12B (an `mmproj` file exists upstream, wiring deferred when 12B
  was added).
- RAM/VRAM detection + model recommendation UI — not started.

---

## Infrastructure

### Recently completed (2026-08-20)
- **RESOLVED 2026-12-03:** the Access gate on `cdn.ecoinference.ai` was removed — anonymous
  model downloads work (see the 2026-12-03 mobile entry). `releases.ecoinference.ai` no
  longer redirects to the Access login either (HEAD / → 405, no 302); an
  `electron-updater` check is still untested.
- **CDN access check — `cdn.ecoinference.ai` and `releases.ecoinference.ai` are still
  gated behind a Cloudflare Access login.** First found in the 2026-08-20 repo audit and
  re-verified by live probe the same day: both hosts 302-redirect to
  `round-salad-4639.cloudflareaccess.com`, so anonymous model downloads and
  `electron-updater` release checks fail. The B2 origin (`f005.backblazeb2.com`) is still
  publicly reachable. Fix lives in the Cloudflare Zero Trust console — remove these hosts
  from the Access application or add a bypass policy. **Open question before fixing:
  confirm whether the gating was deliberate.**

---

## Reference: findings from PocketPal AI analysis (not EcoInference bugs)

- Two real bugs found in PocketPal AI itself via hands-on testing (interrupted-generation
  repetition loop on backgrounding; GPU/Adreno decode hang) — not yet filed upstream, user
  opted to hold for now.
- Both are upstream's bugs, not ours. The transferable lessons (backgrounding behavior,
  Adreno GPU decode) are folded into [docs/ENGINEERING_NOTES.md](docs/ENGINEERING_NOTES.md).

## Reference: AIFlutter viability test (untracked in this repo, `AIFlutter/`)

A standalone diagnostic app, not part of the shipped product, built to re-check whether
Flutter's LiteRT-LM bindings (the original reason EcoInference went native) are viable today.
Result: `flutter_gemma`/`flutter_gemma_litertlm`'s FFI-based binding passes all 5 diagnostic
tests (chat, tool calling, cancellation, GPU backend, vision) on both Android and iPhone 15
Pro. **Decision (2026-07-25): stick with native mobile + Electron desktop regardless** — the
finding is good to have on record but isn't changing the architecture. The one test never run
(background-interrupt, the one that actually mirrors PocketPal's Bug A) is a non-blocking
loose end given that decision.
