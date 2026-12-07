# Related Projects

Several things carry the EcoInference name. They are **separate products in separate
repositories**, and conflating them causes real wasted work — most often by proposing that a
feature from one be ported into another.

This page exists to draw the boundaries.

---

## What's in *this* repo

**EcoInference Local** (`ecoinference/ecoinference-local`) — on-device AI. Three independent native clients (iOS, Android, Electron
desktop) that share a Firebase backend and a B2/Cloudflare model CDN. Inference runs on the
user's own hardware; a cloud tier exists only as an explicit fallback the user can see and
override.

The three clients mirror each other's features deliberately but share no code. See
[PRIOR_ART.md](PRIOR_ART.md) for why that's the architecture.

---

## EcoInference Remote — separate repo

The counterpart this repo's name is set against: **local** runs the model on the user's
hardware, **remote** never does.

A **pure API client. No local model ever runs.** Two OpenAI-compatible backends behind one
code path (different base URL, key and model name): a self-hosted vLLM server, and Qwen 3.8
MAX via Alibaba's API. Three clients of its own — Electron desktop, Kotlin/Compose Android,
and a SwiftUI iPad app. Single-user, no auth.

From a user's point of view it resembles what this app does. The plumbing is entirely
different: no model downloads, no bundled inference binary, no llama.cpp or LiteRT-LM.

> **Decided 2026-10-20, not yet built:** Remote will ship Cactus Needle 3 as a routing
> embedder ([ROUTING_THREE_TIER_DECISIONS.md](ROUTING_THREE_TIER_DECISIONS.md) D7). It still
> never runs a *chat* model on the device; "no local model ever runs" stops being literally
> true once that lands.

> Its own `STATUS.md` is the source of truth for its feature state, and `API-NOTES.md`
> records what its API actually does as opposed to what its docs claim. Read those there;
> don't infer its behavior from this repo.

### The standing rule: features do not flow between them

**Do not port an EcoInference Remote feature into the iOS, Android or desktop apps here, and
do not treat a feature's absence in Remote as a gap to close.** This was stated explicitly on
2026-08-11.

The reason is that they have different premises — one runs inference on the device, the other
never does. Treating them as a family that must stay in parity would generate a lot of
pointless work and would drag on-device-irrelevant features (server configuration, provider
switching, cloud retry) into apps with no use for them.

**The cross-platform parity rule in [CODE_CONVENTIONS.md](CODE_CONVENTIONS.md) governs iOS ↔
Android within this repo only.** It does not reach Remote in either direction.

**Amendment, 2026-10-20: the router contract is shared.** The routing rules schema, the tier
resolver's semantics and the routing corpus format are a common specification across Local
and Remote, so that the same prompt and the same availability produce the same tier in both.
This shares a *contract*, not features: each repo still adopts a tier, a setting or a UI
element only by its own recorded decision, and the absence of a feature in one repo is still
not a gap to close in the other. See [ROUTING_THREE_TIER.md](ROUTING_THREE_TIER.md) and
decision D1 in [ROUTING_THREE_TIER_DECISIONS.md](ROUTING_THREE_TIER_DECISIONS.md).

### What *does* flow: lessons, not code

This repo's history is a catalogue of already-paid-for mistakes, and reading it before
building the equivalent elsewhere is cheap. Two that have already paid off in Remote:

- **"Try with Cloud" shipped a bug where the retry silently dropped the attached image** —
  avoided there by slicing the real message array rather than rebuilding the turn.
- **Badge colors drifted from Apple's systemIndigo `#5E5CE6`** until it was flagged — matched
  deliberately there from the start.

Borrowing a hard-won lesson creates no obligation to push anything back.

---

## ecoinference.ai — separate repo

**`github.com/ecoinference/ei-website`** — private. Eleventy static site, deployed by
`npm run dist` → FTP → Apache on a VPS. GitHub is not in the deploy path at all; pushing and
deploying are independent.

Private deliberately: it is a marketing property, not something anyone needs to fork, and a
public repo would only add a standing "never commit anything sensitive here" burden. That is
the opposite of the calculus for *this* repo, where forks are the entire point.

It also hosts four white papers aimed at a general audience, *The Case for Greener AI* among
them.

The three items that used to be listed here are all done as of 2026-08-21:

- **The open-source release is announced** — a homepage section introduces the apps and links
  here. It notes that MIT covers the code, not the Gemma weights. It first stated a fork-only
  policy; since 2026-12-06 it says pull requests and issues are welcome and links
  CONTRIBUTING.md and SECURITY.md. Verified live both times.
- **™ markings are applied** — nav brand site-wide, plus the first body use of the bare word
  mark. Not on page titles, alt text, or repeat mentions, for the reasons in
  [LICENSING_RATIONALE.md](LICENSING_RATIONALE.md#trademark-strategy).
- **The repo moved off the personal account** to the org, with all 23 commits re-authored to
  `info@ecoinference.ai`.

Two things worth knowing before touching it:

**The CMS backend is repo-specific.** `src/admin/config.yml` names
`ecoinference/ei-website` as its Decap backend. Signing into `/admin` needs an account with
access to the org repo, and the value has to change if the repo ever moves again.

**Check for stale git locks if commits mysteriously fail.** That repo sat unable to commit for
three weeks behind three zero-byte lock files from a crashed git process, with no error
surfaced until someone tried to commit. It silently held back a published white paper, a
broken About image, and a corrected arithmetic error. `find .git -name "*.lock"` — and confirm
no git process is actually running before removing any.

---

## Fine-tuned domain models — planned, not started

Bird and homework-helper models trained on separate hardware and delivered *into this repo's*
clients through the existing B2 + Remote Config pipeline. Unlike the projects above, this one
does reach into this codebase — it needs Remote Config schema changes, Models-tab work, and a
new Firestore collection with rules to match.

See [ROADMAP_FINETUNING.md](ROADMAP_FINETUNING.md).

---

## AIFlutter/ — in this working tree, not in the product

A throwaway diagnostic harness that re-tests whether Flutter's LiteRT-LM bindings are viable
today. Untracked, not shipped, and not part of the build. See
[PRIOR_ART.md](PRIOR_ART.md#the-re-check-aiflutter-2026-07-25) for what it found and what's
still untested.
