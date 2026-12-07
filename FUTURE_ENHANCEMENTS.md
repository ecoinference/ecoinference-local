# Open Items and Future Enhancements

Things known to be incomplete, deferred, or worth doing. `STATUS.md` records what *has*
happened; this file records what hasn't.

Ordered roughly by whether it blocks something.

---

## Blocking: before this repo goes public

**Nothing.** Both items that used to sit here are closed.

- **The two HuggingFace tokens are dead.** A 2026-07-30 audit found `hf_eLEvJKgE…OEWB` (in
  `AIiOS/Local.xcconfig`) and `hf_mJjDwmae…UUsj` (in the since-removed Flutter
  `settings_service.dart`) live in git history, and recorded them as unrevoked. Verified
  2026-08-20 against `https://huggingface.co/api/whoami-v2`: **both return 401.** They are
  revoked or deleted and authenticate nothing.

  The blobs are still in history — they were never in the binary purge — but they carry no
  live credential. To re-check any suspect token yourself:

  ```bash
  curl -s -o /dev/null -w "%{http_code}\n" \
    -H "Authorization: Bearer <token>" https://huggingface.co/api/whoami-v2
  ```

  `200` means live (and the body names the owning account); `401` means dead. Note that
  HuggingFace's token list masks the **last** four characters while leaked values are usually
  recorded by their **first** — you cannot match them by eye, which is exactly what made this
  look unresolved for three weeks.

  Nothing in the apps authenticates to HuggingFace any more; models come from the project's own
  B2/Cloudflare CDN. The `authToken` parameter on `DownloadService` is an unused seam.

- **The CLA is not needed.** It existed only to preserve the ability to relicense later, which
  otherwise requires agreement from every past contributor. With no pull requests, no
  third-party copyright ever enters the codebase, so that right is retained permanently with no
  paperwork. Dropped 2026-08-20 when the license moved to MIT. **Reopened 2026-12-06:** pull
  requests are accepted again, so merged outside code carries its authors' copyright. Revisit
  a CLA (or DCO) only if relicensing away from MIT ever becomes likely.

---

## Next up: routing corpus growth + Needle device gates

**Steps 1–3 of the harness are DONE (2026-09-20)** — corpus, Android JVM runner, iOS mirror
and the enforced cross-platform parity test are built and green, and the Needle 3 embedder
integration shipped on top of them (see [docs/ROUTING.md §4](docs/ROUTING.md) for the full
status). What remains, in order:

1. **Wire Gemini-as-judge to generate labels** rather than hand-labeling (`GeminiService`
   already exists on both platforms), plus the **~30% holdout split** — the shipped
   exemplars/thresholds were tuned against the full 30-case corpus, so the 13/15 conversion
   number is an optimistic bound until re-measured on held-out cases.
2. **Grow the corpus with long expect-local cases** — the deep-reasoning/creative-writing
   thresholds are currently degenerate (grid-floor, effectively always-true) because no
   labeled case constrains them.
3. **Device gates before any release ships the Needle engine** (ROUTING.md §4 items):
   real-device network-silence verification (the Mac strings/lsof pass was clean, but the
   formal gate is hardware). The iOS device run is **done (2026-12-03)** — see STATUS.md. No
   latency gate — Needle 3 is part of the app on every device
   ([docs/ROUTING_THREE_TIER_DECISIONS.md](docs/ROUTING_THREE_TIER_DECISIONS.md) D8).
4. ~~**Run the Android on-device corpus test**~~ — **DONE 2026-12-03** on the Xiaomi
   `24030PN60G` (API 36): 0 regressions, 13/15 known_miss converted (tuning 9/11, holdout
   4/4), embed latency median 10 ms (min 5, max 167) — identical conversion to the iPhone run
   and the Mac GO record. See STATUS.md.
5. ~~**Re-run the Android on-device corpus test with the recency-cue gate**~~ — **DONE
   2026-12-05** on the Xiaomi: 0 regressions, 11/15 known_miss converted, embed median
   9 ms — same as iOS (exemplar config v2: current events 0.24, sensitive 0.25). ce-02/ce-05 (cue-bearing news questions
   scoring 0.21) could be won back with more current-events exemplars — re-check the
   cue-bearing everyday cases (`cue-*`) stay local if so (STATUS.md 2026-12-03).

The original harness rationale, kept because it still governs step 1: the judging question is
**"was local good enough?"** and not "which answer is better" (otherwise everything routes to
cloud), and **local-retention is a headline metric** because accuracy alone is gamed by a
router that sends everything to cloud and is never wrong.

**TODO — crisis wording review (D9, before it ships).** Review the crisis resource card's text,
the per-region resource list (verify every number) and the safe-messaging system instruction
against published safe-messaging guidance and with someone qualified. Drafts and structure are
in [docs/ROUTING_THREE_TIER_DECISIONS.md](docs/ROUTING_THREE_TIER_DECISIONS.md) D9; the
`mentionsCrisis` exemplars are not drafted yet.

**TODO — website: say the repo takes pull requests and issues.** Since 2026-12-06 the repo
accepts both (README, CONTRIBUTING), but the ecoinference.ai homepage section that announces
the open-source release still calls it fork-only. Update that wording (in the website's own
repo) to welcome PRs and issues, link CONTRIBUTING.md, and keep the note that security reports
go privately via SECURITY.md.

---

## Correctness gaps

- **~~iOS has not been compile-verified since the 2026-08-21 spelling sweep.~~ RESOLVED
  2026-09-20:** the full app target now builds (`** BUILD SUCCEEDED **`, Swift compile +
  link) during the Needle 3 router integration, which compile-verifies everything since the
  sweep. **Root cause of the "Install Python stdlib" failure found:** the phase converts
  binary `.so` packages to `.framework`s and codesigns each with
  `EXPANDED_CODE_SIGN_IDENTITY` — when that expands empty (CLI builds with
  `CODE_SIGNING_ALLOWED=NO`, or no signing identity configured), `codesign` fails with
  `no identity found` and the phase aborts the build before any Swift compiles. Working
  CLI incantation: `xcodebuild build … CODE_SIGNING_ALLOWED=NO
  EXPANDED_CODE_SIGN_IDENTITY='-'` (passing `CODE_SIGN_IDENTITY='-'` instead does NOT work —
  the iOS 26.5 SDK rejects ad-hoc signing as a configured identity; overriding the expanded
  variable directly satisfies the script only). The script itself still deserves a guard for
  the empty-identity case. Keep the trap note that hid this: `xcodebuild … | tail -n`
  reports the *pipe's* exit code, so the shell says 0 while the log says
  `** BUILD FAILED **`. Grep the literal marker.


- **Profile sync and avatar upload have never successfully run end-to-end.** Deploying the
  security rules on 2026-08-04 revealed that the Firestore database and the Storage bucket
  had never been created — `UserProfileService` had been failing silently on every launch
  since it was written. Both backends now exist and are rule-protected, but the feature has
  never actually been exercised. Any account created before 2026-08-04 has an auth user with
  no `users/{uid}` document, so the migration path for those accounts needs testing too.

- **Desktop offline auth fix is unverified.** `f21c03a` fixed the `file://`-origin
  persistence bug that made the packaged app demand a network login on every launch. It was
  build-verified only — the bug can't be reproduced from macOS. Test on Windows: sign in
  online, quit, disconnect, relaunch; you should land straight in the app.

- **The packaged Windows `.exe` has never been verified end-to-end** the way the macOS build
  was. Tooling is wired (`package:win` runs `electron-vite build` first) but a real run with
  a bundled `llama-server.exe` hasn't happened.

- **iOS `unload()` may leak native memory.** Reloading the model between tests made failures
  *worse*, not better — resident memory climbed across reload cycles until even a freshly
  created engine failed. That's consistent with a leak but isn't proof. Answering it needs
  Instruments or a memory graph; it is not diagnosable from source. See
  [docs/ENGINEERING_NOTES.md §2](docs/ENGINEERING_NOTES.md).

---

## Parity gaps (one platform has it, the other doesn't)

The three clients are independent implementations that deliberately mirror each other, so
these are drift, not design.

- **RAM gate → iOS.** Android now reads total device RAM and warns before loading a model
  that won't comfortably fit (`ModelCard.kt`, driven by `ModelInfo.minRamMb`). iOS has no
  equivalent, no per-model description field to carry the warning, and its existing 600/1500
  MB thresholds predate the tablet measurements that motivated the gate.

- **"Show Python" collapse → iOS.** Android hides generated Python behind a toggle so the
  answer isn't pushed off-screen (`MessageBubble.kt`, `e9f3c4f`). Not ported, and **not yet
  eyeballed on Android either** — build-verified only.

- **iOS E4B vision is disabled**, Android's is not. E4B's larger SigLIP encoder has ops that
  aren't XNNPack-delegatable in the current native LiteRT-LM build. The Kotlin SDK has no
  equivalent gap. See the MLX note below.

---

## Deferred by explicit decision

- **MLX Swift for iOS E4B vision.** Apple's Metal-native ML framework could potentially run
  vision on `gemma-4-e4b-it-4bit` (5.18 GB on `mlx-community`) where LiteRT-LM can't. Target
  device discussed was an iPad Pro M5 with 16 GB. **No prototype built** — explicitly
  deferred ("let's hold off… we will return to this later", 2026-07-29). Would mean carrying
  a second inference runtime on iOS only, which is the real cost.

- **Mobile model downloads still use the presigned-URL Firebase Function round-trip**, not
  the direct public-CDN pattern desktop moved to. Not broken — just the older and costlier
  path. The B2 models bucket is already public and CDN-fronted.

- **Avatars are still on Firebase Storage**, not migrated to B2 alongside the models.

- **Bundling GenieX or QAIRT into the Windows ARM64 installer.** Tempting, because it would
  remove a manual setup step. **Don't start before confirming redistribution rights with
  Qualcomm** — the terms sit behind a developer-portal click-through with no published text,
  and could rule the approach out entirely. Today nothing from Qualcomm ships in this app, so
  QAIRT's terms don't bind the project at all; bundling changes that. See `README.md`.

- **Code signing** (macOS notarization + Windows Authenticode) — deferred until the app is
  more stable. Without it `electron-updater` can detect and download updates, but installs
  may be Gatekeeper-blocked.

- **Trademark registration** — the free path was chosen. Contact the UIC trademark clinic
  (`law-tmclinicinfo@uic.edu`) when ready. `TRADEMARK.md` and the ™ markings on public
  surfaces already build the common-law evidentiary record in the meantime.

---

## Not started, no design yet

- **Sharing prompts / friending.**
- **Vision for Gemma 4 12B on desktop** — an `mmproj` file exists upstream; wiring was
  deferred when 12B was added.
- **x64 (Intel) `llama-server` cross-compile** — the macOS build is arm64-only.
- **RAM/VRAM detection and model recommendation UI on desktop.** Mobile now has the beginnings
  of this in the RAM gate; desktop has nothing.
- **A smaller or more aggressively quantized mobile model.** The measurements in
  [docs/DEVICE_TESTING.md](docs/DEVICE_TESTING.md) show mid-range hardware is slow on *either*
  backend — ~5 chunks/s with a 30–48 s wait on E2B. Backend tuning won't fix that; model size
  is the lever.

---

## Known limitations that are not bugs

Recorded so they don't get rediscovered and "fixed."

- **iOS text-only models can't truly reset a conversation.** The SDK allows one session per
  engine lifetime, so the native KV-cache accumulates every "reset" turn forever. Enough
  independent conversations on one loaded model exhausts the real context ceiling. Mitigated
  with auto-recovery (force-unload + reload) rather than fixed. See ENGINEERING_NOTES §2.

- **E4B's context ceiling is 4096 and cannot be raised.** Setting 8192 loads fine and then
  fails the first generation outright — the `.litertlm` bundle was compiled for 4096.

- **`chat()`'s `maxTokens` parameter is dead code** (`LiteRtLmEngine.swift:866`) — never
  referenced in the function body. The real per-turn cap is a hardcoded 2048 set at `load()`.

- **Android API 29 and below are out of scope.** `.litertlm` models need API 30+; a Galaxy S9
  was confirmed to hard-fail loading `libLiteRtLm.so`.

---

*Previously this file described a Morse-code receiver screen for the Flutter version of the
app, which no longer exists. That design is in git history if anyone wants it.*
