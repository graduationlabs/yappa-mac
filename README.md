<p align="center">
  <img src="docs/assets/icon.png" alt="Yappa" width="128">
</p>

<h1 align="center">Yappa</h1>

<p align="center">
  <strong>Local-first dictation for macOS.</strong><br>
  Press a shortcut, talk, and the words land where you're typing.<br>
  Personal, private, and open source.
</p>

<p align="center">
  <a href="https://github.com/graduationlabs/yappa-mac/releases">Download</a> •
  <a href="#features">Features</a> •
  <a href="#cli">CLI</a> •
  <a href="docs/development.md">Development</a> •
  <a href="docs/design.md">Design</a>
</p>

---

Everything runs on your Mac. No accounts, no cloud, no tracking—the network is only used when you choose to download a speech or cleanup model.

Requires **macOS 26 or later** on **Apple Silicon**.

## Install

**Homebrew:**

```sh
brew install --cask graduationlabs/tap/yappa
```

For beta pre-releases:

```sh
brew install --cask graduationlabs/tap/yappa@beta
```

**Manual:**

1. Download the latest `Yappa-*-arm64.zip` from [GitHub Releases](https://github.com/graduationlabs/yappa-mac/releases).
2. Unzip and drag **Yappa.app** into **Applications**.
3. Open **Yappa**—a five-step walkthrough guides you through permissions (Microphone and Accessibility), your shortcut, cleanup, review mode, and where the dictation pill sits.

## Features

- **Local speech recognition** — runs on-device using Parakeet or Apple's speech models.
- **Dictation pill** — sits at the top, bottom, or floating near your cursor, with an optional review mode before pasting.
- **Spoken numbers as digits** — *"twenty five"* becomes `25` in English, German, Spanish, and French.
- **Optional on-device cleanup** — removes fillers and fixes punctuation using Apple Intelligence or S1-mini (off by default).
- **Name dictionary** — teach Yappa spellings you care about in Settings, with `Control+Command+W` on selected text, or via `yappa words`.

## CLI

Yappa includes a `yappa` command-line tool inside `Yappa.app/Contents/MacOS/yappa`:

- `yappa setup` — interactive terminal setup (or `yappa setup shortcut`, `speech`, `cleanup`, `review`, `position`, `colors`, `typing`)
- `yappa start` / `stop` / `status` — manage the background service
- `yappa words add <word> --heard <heard>` — manage your name dictionary
- `yappa doctor` — check permissions, config, models, and shortcut conflicts

## Development

Want to build from source or contribute? See [docs/development.md](docs/development.md).

## License

[MIT](LICENSE), except the Graduation Labs marks in [Resources/brand](Resources/brand/README.md).

---

<p align="center">
  <a href="https://graduationlabs.co">
    <img src="Resources/brand/lockup-white.svg" alt="Graduation Labs" width="180">
  </a><br>
  <sub>a [graduation labs.] production, 2026.</sub>
</p>
