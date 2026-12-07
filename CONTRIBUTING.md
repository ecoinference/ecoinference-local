# Contributing

**Pull requests are welcome.** For a while they were closed automatically, because there was
nobody available to review them. There is now: open PRs are read a couple of times a week, so
expect a reply within a few days rather than a few hours.

## What makes a PR easy to merge

- **Keep it to one change.** A focused fix or feature is reviewed fast; a mixed bag waits.
- **Say how you tested it.** Name the device or simulator and the model (E2B or E4B). Changes
  to inference, routing or tool calling behave differently on real phones than in tests, so a
  line like "tested on a Pixel 8 with E2B" helps a lot. See
  [docs/DEVICE_TESTING.md](docs/DEVICE_TESTING.md).
- **Keep iOS and Android in step.** Shared behaviour (routing, tool-call parsing, the agent
  loop) lives in parallel Swift and Kotlin code. A change to one usually needs the other; if
  you can only do one side, say so in the PR.
- **Run the tests you touched.** The router corpus in `tests/router/` is checked on both
  platforms; if your change affects routing, add a case there.

## License of contributions

By opening a pull request you agree that your contribution is licensed under the project's
[MIT license](LICENSE), the same terms the rest of the code is under.

## Issues

Issues are open, and read a couple of times a week like pull requests. A useful bug report
names the platform, the device, the model (E2B or E4B) and the exact prompt, and says what you
expected and what happened. The app's debug log helps too; see
[docs/DEVICE_TESTING.md](docs/DEVICE_TESTING.md) for where to find it.

**Security problems are the exception:** please report them privately, not in a public issue —
see [SECURITY.md](SECURITY.md).

## Forking

Forking remains the fastest route and needs no permission at all. [FORKING.md](FORKING.md)
covers everything hardcoded to this deployment that you'll need to point at your own.

If you build something with this, I'd enjoy hearing about it: **info@ecoinference.ai**. That's
an invitation, not a support channel.
