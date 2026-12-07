# Mobile Inference Runtime — the Reasoning

**Decision: the iOS and Android apps run Gemma 4 through LiteRT-LM, in two native apps.** The
desktop app uses llama.cpp instead (see [DESKTOP.md](DESKTOP.md)).

This file records *why*, what it has cost, and what would make it worth revisiting. No single
decision was written down when the choice was made in April 2026; this was reconstructed on
2026-12-06 from the commit history, [ENGINEERING_NOTES.md](ENGINEERING_NOTES.md),
[PRIOR_ART.md](PRIOR_ART.md), [MODEL_EVALUATIONS.md](MODEL_EVALUATIONS.md) and STATUS.md.
Statements marked *(inferred)* are reasoning, not a recorded fact.

---

## How it got here

| Date | Commit | What changed |
|---|---|---|
| 2026-04-22 | `d2addd7`, `b36316c` | First mobile client in Flutter, on a native MediaPipe bridge, then the `flutter_gemma` plugin |
| 2026-04-23 | `d0c9710` | Switched to Google's Gemma 4 E2B/E4B `.litertlm` models from `litert-community` |
| 2026-04-27 | `0a0b9ac` | Native Kotlin app: MediaPipe Tasks GenAI replaced by LiteRT-LM |
| 2026-04-28 | `3df7be5` | Native Swift app on LiteRT-LM |
| 2026-07-25 | — | A Flutter test app (`flutter_gemma_litertlm`) passed all 5 checks on both phones; decided to stay native anyway (STATUS.md, AIFlutter reference) |

Flutter's LiteRT-LM bindings were not usable in April — STATUS.md calls that "the original
reason EcoInference went native". By July they were, but the native apps were working and the
decision was not reopened.

## Why LiteRT-LM

- **The models ship in its format.** Google publishes Gemma 4 E2B and E4B as `.litertlm`
  bundles. The same file runs on iOS and Android, so there is one download pipeline and one
  set of model files on the CDN.
- **It is Google's own runtime for Gemma on phones**, and the successor to the MediaPipe LLM
  API the project started on. Vision works out of the box on most model/platform combinations.
- **GPU on both phones.** Measured: 25–32 tokens/s decode on the iPhone 15 Pro; under 1 s to
  first token with E2B on the Xiaomi 24030PN60G. Local-first routing depends on local answers
  being this fast.
- **Apache 2.0**, so it can be redistributed inside the apps. Attribution is in `NOTICE`.
- *(inferred)* The realistic alternative in April was llama.cpp with GGUF conversions, which
  would have meant leaving Google's Gemma packaging and converting models ourselves.

## What it costs

- **Two native apps.** LiteRT-LM has no mature bridge for a cross-platform framework, unlike
  llama.cpp, which PocketPal AI uses to ship iOS and Android from one React Native codebase
  ([PRIOR_ART.md](PRIOR_ART.md)). Every router, parser and tool fix is written twice, in Swift
  and Kotlin, and kept in step by parity tests.
- **iOS uses the C API through prebuilt dylibs**, a lower level than Android's Kotlin SDK, and
  it carries the worst limits:
  - **Vision is disabled on E4B**: 162 of 1,477 SigLIP encoder ops are not XNNPack-delegatable
    in the current build. E2B vision works. Android has no such gap.
  - **One session per engine for text-only models.** `resetConversation()` cannot free the
    native KV cache, so long use exhausts the context and the engine has to be reloaded.
- **A 4,096-token context**, compiled into the E4B bundle. Raising it makes the first
  generation fail. This is why the tool prompt was cut to about 2,900 characters.
- **Sharp edges on Android.** Cancelling without `cancelProcess()` first crashes
  `liblitertlm_jni.so`; the conversation is rebuilt every turn, which caused the replayed-image
  bugs.
- **No NPU on mobile.** Both apps run on the GPU. llama.cpp-based apps can reach Qualcomm's
  Hexagon NPU.

Details of each are in [ENGINEERING_NOTES.md §1–2](ENGINEERING_NOTES.md).

## Alternatives on record

| Option | Status |
|---|---|
| llama.cpp / GGUF | Used by the desktop app. On mobile it would make a shared codebase possible again, and reach the NPU. Not tried on mobile. |
| MLX (Apple) | Considered only as a second backend for E4B vision on iOS. Deferred, no prototype ([MODEL_EVALUATIONS.md](MODEL_EVALUATIONS.md)). |
| Flutter `flutter_gemma` | Viable since July 2026; not adopted. |
| MediaPipe LLM API | Replaced in April 2026. |

## When to revisit

The trade so far: Google's own Gemma models and GPU speed on both phones from day one, in
exchange for two native codebases and the iOS limits above. Reopen it if:

- one shared mobile codebase becomes a goal (points to llama.cpp, or Flutter on LiteRT-LM);
- NPU inference on phones becomes worth the switch (points to llama.cpp or a vendor SDK);
- a model the project wants is not published as `.litertlm`;
- the iOS E4B vision gap or the 4,096-token ceiling starts blocking real features.
