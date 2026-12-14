# Yappa Mac

Local-first speech-to-text for macOS.

**Status:** early development. Some commands are not built yet. See the [design](docs/design.md).

## The menu bar app

`make build` puts Yappa into `.build/Yappa.app`. `make br ARGS=start` builds it and runs it in the background, also after a restart; opening the app does the same. Its menu bar icon shows whether it is ready, pastes the last dictation, shows the everyday settings, opens the settings window and quits. Edits to the file apply without a restart, except for the speech model. macOS asks for the microphone and Accessibility permissions the first time.

## Setup

The first time the app runs, a five-step walkthrough covers the permissions, the shortcut, cleanup and review, and where the dictation pill sits. It can be shown again from Settings. In a terminal, `yappa setup` asks the same kind of questions, and `yappa setup shortcut` (or `speech`, `cleanup`, `review`, `position`, `colors`, `typing`) changes one part. Nothing is saved until every question is answered.

## Names

Names and terms that should be spelled your way are replaced in what you dictate. Add them in Settings, or with `yappa words add Yappa --heard yapper`; `yappa words list` and `remove` do the rest. You can also select a name anywhere and press Control+Command+W, or let Yappa ask after you have fixed the same one twice in review. They are kept in `~/.config/yappa/words.yaml`.

## Doctor

`yappa doctor` checks the config, the running service, its microphone and Accessibility permissions, the downloaded models and clashes with macOS shortcuts, and prints a fix for each problem. It changes nothing, and exits with an error when there is a problem.

## Numbers

Spoken numbers are written as digits: "twenty five" becomes "25". **This works in English, German, Spanish and French only.** In every other language the words are left as said. It is on by default; `numbers: false` in `~/.config/yappa/config.yaml` turns it off.

## Cleanup

Cleanup removes fillers and fixes punctuation with Apple's on-device model, so it needs Apple Intelligence turned on. It is off by default: set `cleanup.enabled: true` in `~/.config/yappa/config.yaml`, or press C while dictating to turn it on for that dictation. S1-mini, the planned default, is not built yet.

## Development

Needs Xcode 26 or later and `pre-commit`. Run once per clone to install the hooks:

```sh
make hooks
```

Local builds are signed with your Apple Development certificate if you have one (or set `SIGN_IDENTITY`), so macOS keeps the Accessibility permission after a rebuild. Without one, you have to grant it again each time.

| Command | What it does |
| --- | --- |
| `make build` | Build |
| `make run` | Run the last build (`ARGS=--help` passes arguments) |
| `make br` | Build and run |
| `make clean` | Remove all build output |
| `make test` | Run the tests |
| `make lint` | Check style and formatting |
| `make fmt` | Format the code |

Changes reach `main` through pull requests, which are squashed. Commit messages and pull request titles follow [Conventional Commits](https://www.conventionalcommits.org), from which versions and the changelog are generated.

## License

[MIT](LICENSE), except the Graduation Labs marks in [Resources/brand](Resources/brand/README.md).
