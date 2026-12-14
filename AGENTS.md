# Instructions for agents working on Yappa

**Read [HANDOFF.md](HANDOFF.md) for the current state, known bugs and decisions.** The agreed design is [docs/design.md](docs/design.md).

## How to work with the owner

These matter more than anything else here. Past sessions went badly wrong when they were ignored.

1. **Do exactly what was asked.** Any extra variant, change, test, experiment or follow-on step is proposed in one sentence and waits for a yes.
2. **A question or a complaint is not a request to change code.** Answer it, then wait. An "okay" followed by a different question is not a yes. So is "I'll do X unless you object": it is not asking.
3. **One step at a time.** Show the result and wait. Decide design (look, sound, behaviour) together before writing app code. Agreement on a design is not permission to build all of it.
4. **Never touch a finalised behaviour without asking.** Read docs/design.md and the owner's own words before any change, and build exactly that, complete: UI, onboarding, progress, errors.
5. **Review against the agreed plan before handing over or opening/merging a PR.** Check every item in the agreed plan and verify it is implemented and tested before saying it is ready.
5. **Claim only what you read or ran.** Say what was measured, what was only tested and what was not checked. Say what is missing before handing over.
6. **Verify before saying "fixed".** For windows and placement, measure the running app (window bounds from `CGWindowListCopyWindowInfo`, the Dock's Accessibility rectangle). Passing tests are not enough.
7. **Ask before anything that uses the screen, keyboard or clipboard.** Do not open windows, click or capture the screen to check UI: the owner checks the live app and reports. An off-screen render is not the live window; say so.
8. **Answer every part of a question,** with complete and consistent results. Show what is finished when asked. Run what is on disk before downloading. Keep raw outputs.
9. **Research before proposing** a solution to a common problem; say what was read.
10. The owner often **dictates**, so a word such as "don't" can be missing. If a message contradicts itself, ask.
11. When the owner is frustrated: stay brief, say what went wrong once, say the state (what is running, what changed), and do not add anything.

## Never

- Never download a model, or anything else onto a user's computer, without their explicit yes, in the app or in setup.
- Never call a paid model API without the owner's permission. A key in the environment is not permission.
- Never commit, push, merge, restart the app, reset permissions or delete files or branches beyond what was asked (see the merge rule below).
- Never force push, change repository settings, install apps, or search the machine for keys.
- Never work around a permission check or a blocked command.
- Never start S1-mini variants, extra evaluations or other long jobs unasked.
- Never stop programs you did not start.

## Git and GitHub

- Every topic gets a GitHub issue (`graduationlabs/yappa-mac`) and its own tests in the same change.
- Work on a branch; `main` is protected. Squash merge.
- **Merging:** for simple fixes, create the PR, watch CI in the background, and squash-merge automatically once checks are green. For bigger or complicated changes, create the PR and ask for approval before merging. After merging to `main` and pulling locally, rebuild and restart the app (`make build` and `yappa stop` / `yappa start`).
- Conventional commits; the PR title too.
- Never write close/fixes/resolves right before `#N` unless it should close, not even after "not". Write "Part of #N". Check the open issues after a merge.
- Attribution: `.claude/settings.json` sets `Co-Authored-By: Claude <noreply@anthropic.com>` for Claude. For Antigravity (Gemini), use `Co-Authored-By: Antigravity (Gemini) <noreply@google.com>`. No credit in the README.
- The repository is public: no private paths, data or transcripts in commits.

## Code and UI

- **Use the system's components or an established library. Hand-roll nothing.** The pill is the only custom UI of substance.
- **Before writing any UI, read Apple's current design system** (Human Interface Guidelines and the latest new-design sessions) as a whole. Look at how the owner's app Sage does it first: the `waves` project, rules in its `files/Design_Reference.md`.
- Mac: switches `.toggleStyle(.switch)`; selectors `.pickerStyle(.tabs)` (macOS 27) with `.labelsHidden()`, `.buttonSizing(.flexible)`, `.controlSize(.large)`; buttons `.buttonStyle(.glass)`.
- Keep it simple: no custom restyling, and do not copy more of another app than asked.
- Windows: Settings resizes and maximizes (a `Window` scene, not SwiftUI's fixed `Settings` scene); the walkthrough has a fixed size; neither goes full screen. Dock icon only while a window is open.
- With Swift Package Manager builds, check the SDK recorded in the binary (`vtool -show-build`): it can record the deployment target instead of the real SDK.
- Before handing over UI, check alignment and consistency on an off-screen render: icons on the text's baseline (`HStack(alignment: .firstTextBaseline)`), one colour for text and marks that belong together, one shape and size for controls.
- Terminal UI is [Noora](https://github.com/tuist/Noora).
- Always dark. Branding: walkthrough has bear and wordmark at the bottom centre; settings ends with "a [wordmark] production, <year>."; the menu has a small bear and wordmark. All link to graduationlabs.co. `Resources/brand/` is **not** MIT.
- A new package, model, icon or sound is added to `NOTICES.md` and `yappa notices` in the same change.
- Keep the app small.

## Commands

```sh
make hooks   # once per clone (tell the owner to run it)
make build   # release build into .build/Yappa.app
make br ARGS=start
make test
make lint
make fmt
```

- Checks are local pre-commit hooks in `.pre-commit-config.yaml`: lint, format check, tests, conventional commit message. No CI beyond what the owner asked for; here they asked for CI and a protected `main`.
- The owner's general rule is that tooling runs in Docker (`Dockerfile.dev`, `make` targets, run as their user, caches in `/tmp`) and that no dependencies or `.venv` are left on the host. A Mac app builds on the host with Xcode; do not install anything else there.
- `.gitignore` covers `__pycache__/`, `.venv/`, `.ruff_cache/`, `.pytest_cache/`, `*.egg-info/`, `.worktrees/`.

## Writing

Match the reader. For anything meant for someone else, tell the owner who you took the audience to be. Keep answers short and decision-focused.
