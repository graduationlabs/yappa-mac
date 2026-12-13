# Yappa Mac

Local-first speech-to-text for macOS.

**Status:** early development. The commands exist but do nothing yet. See the [design](docs/design.md).

## Numbers

Spoken numbers are written as digits: "twenty five" becomes "25". **This works in English, German, Spanish and French only.** In every other language the words are left as said. It is on by default; `numbers: false` in `~/.config/yappa/config.yaml` turns it off.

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

[MIT](LICENSE)
