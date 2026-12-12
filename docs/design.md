# Yapper Mac design

A small, local-first dictation tool for macOS: press a shortcut, talk, and the text lands in the field you are in.

Status: agreed. The open points at the end are decided as we build.

## Shape

- A command line tool written in Swift, running in the background and started at login.
- macOS only. Linux and Windows would be a separate build, sharing this design and the config, history and stats formats where possible.
- A menu bar menu may come later. A pill overlay is the only UI in version one.
- Everything runs on the Mac. No tracking. The network is only needed to download models.

## Setup (`yapper setup`)

1. Grant microphone and Accessibility permissions.
2. Pick a speech model, which is then downloaded.
3. Turn cleanup on or off. Turning it on downloads its model.
4. Press the shortcut to use.
5. Pick the recording mode.
6. Turn review on or off.
7. Enter your typing speed, used to estimate time saved. Press Return to accept the default of 52 words per minute.
8. Yapper starts and is set to start at login.

## Shortcut

- Any single key or combination.
- There is only one dictation shortcut. A new one replaces the old everywhere, and the running service picks it up at once.
- Clashes with macOS shortcuts are flagged. Setup tests the shortcut and asks whether anything else reacted, because other apps' shortcuts cannot all be detected.

| Mode | Behavior |
| --- | --- |
| `hold` | Records while the shortcut is held. Silence is ignored. |
| `tap` | Press to start, press again to stop. Silence also stops it. |
| `auto` (default) | Hold or tap. |

The silence timeout defaults to 7 seconds and restarts whenever speech is heard. `0` turns it off. A small speech detection (VAD) model detects speech.

## Dictation

1. Click into a text field and press the shortcut. A sound plays and the pill appears at the bottom.
2. Talk. The text shows live in the pill, which does not take the cursor away from the field.
3. Stop by releasing, pressing again or staying silent.
4. Cleanup runs, if on (see [Cleanup](#cleanup)).
5. With review off (default), the text is inserted. With review on, edit it in the pill and press Return.
6. A sound plays and the pill disappears.

While recording:

| Key | Effect, for this dictation only |
| --- | --- |
| Esc | Cancel. |
| C | Cleanup on or off. |

The C key can be changed in the config.

| Problem | Result |
| --- | --- |
| No speech | Nothing is inserted and cleanup is skipped. |
| Cleanup fails | The uncleaned text is inserted, with a warning. |
| No text field | The text is copied to the clipboard. |
| Cleanup takes too long | As for a failure. The time limit is set when cleanup is built. |
| Password field | Dictation is refused, with a warning and its own sound. |
| Very short press in `hold` mode | Ignored. In `tap` and `auto`, a short press starts recording. |

After inserting, the previous clipboard contents are restored.

## Models

| Job | Candidates |
| --- | --- |
| Speech | Parakeet (a small variant, on the Neural Engine), Apple's speech model |
| Cleanup | S1-mini, through MLX |

[How the cleanup model was chosen](cleanup-models.md).

## Cleanup

One setting: on or off.

1. "um", "uh" and "erm" are removed by a plain rule.
2. [S1-mini](https://huggingface.co/superwhisper/s1-mini) by Superwhisper cleans the text. It is always asked the same way: `[Styling: semi-formal] [Structure: lists] [Context: general]`. It may turn an enumeration of three or more items into a list.

A dictation longer than about 1,000 tokens is split at sentence ends and cleaned in pieces.

S1-mini's license requires that it keeps the name "S1-mini" by "Superwhisper" wherever it is used.

## Name dictionary

In the first version. A list of names and terms, stored as a readable file on the Mac, separate from history. Nobody needs to edit it by hand.

Words are added in three ways:

1. **Select and add:** select the correctly spelled word in any app and press a shortcut. Yapper adds it and matches it to the similar-sounding word in the last dictation.
2. **From review edits:** when a correction sounds or looks like the word it replaced, and has been made twice, the pill asks before adding it.
3. **A command:** `yapper words add`, `list` and `remove`.

Known misspellings are replaced by Yapper itself, with cleanup on or off. S1-mini takes no word list, so cleanup is not given one. No name tagging is used: Apple's `NLTagger` missed most names in a small test.

## About and sign-off

`yapper about` shows the version, license and repository.

Every command that displays information ends with this line, including `about`, `--help`, `status`, `doctor`, `stats`, `history` and `words list`:

```
a [graduation labs.] production, 2026.
```

The year is the current one. The wordmark follows [graduationlabs.co](https://graduationlabs.co): lowercase, with the period, inside square brackets that are dimmed in the terminal. A terminal cannot set the website's typeface (EB Garamond). The line is left out when output is piped or exported, so it never ends up in data.

## History

Off unless the user turns it on. Text only, never audio. `keep_days` defaults to 30, and `0` keeps everything.

- Records are encrypted with a public key, so saving never prompts.
- Reading needs Touch ID or the Mac login password, which unlocks the private key in the Secure Enclave. This needs testing with app signing.
- `yapper history` shows entries. `yapper history clear` deletes them.
- `yapper history export` and `import` move history between Macs. The export file is protected by a one-time password, with plain JSON only on explicit request.

One record, after unlocking:

```json
{
  "id": "0f8c2a9e-5b1d-4c77-9a43-2f6d1e8b7c10",
  "created_at": "2026-12-12T18:42:07+01:00",
  "yapper_version": "0.1.0",
  "duration_seconds": 8.4,
  "app": { "bundle_id": "com.apple.mail", "name": "Mail" },
  "speech_model": "parakeet",
  "raw": "um send the report to priya on friday no thursday",
  "cleanup": {
    "status": "ok",
    "model": "s1-mini",
    "text": "Send the report to Priya on Thursday."
  },
  "edited": null
}
```

`cleanup` is `null` when off, and `status` is `failed` when it did not work. `edited` holds corrections made in review mode.

On disk there is one line per record. Only the ID and time are readable, so old entries can be deleted without unlocking:

```json
{"v": 1, "id": "…", "created_at": "2026-12-12T18:42:07+01:00", "data": "<encrypted record>"}
```

Websites and browser tabs are not recorded.

## Stats

On by default, stored in SQLite on the Mac, with no transcript text. The file is readable only by its owner.

Daily totals per app type: `date`, `app_type`, `yapper_version`, `dictations`, `seconds_spoken`, `words`, `cancelled`, `cleanup_runs`, `cleanup_failures`.

`app_type` is one of `browser`, `email`, `chat`, `documents`, `notes`, `code`, `terminal`, `other`.

`yapper stats` shows the last 30 days with colored graphs in the terminal, `--all` shows everything, and `clear` deletes them. It compares speaking speed with typing speed and estimates the time saved. The typing speed is asked during setup and defaults to 52 words per minute, the average in an [Aalto University and University of Cambridge study](https://www.aalto.fi/en/news/the-traits-of-fast-typists-discovered-by-analysing-136-million-keystrokes) of 168,000 people.

## Config

YAML. All values below are defaults.

```yaml
shortcut:
  key: right_option
  mode: auto            # hold | tap | auto
  silence_timeout: 7    # seconds, 0 = off
  cleanup_key: c        # while recording

speech:
  model: parakeet       # parakeet | apple

cleanup:
  enabled: true

review: false

history:
  enabled: false
  keep_days: 30         # 0 = keep forever

stats:
  enabled: true
  typing_wpm: 52
```

## Commands

`setup`, `start`, `stop`, `status`, `doctor` (checks permissions, models and shortcut clashes), `disable` (stops Yapper and does not start it at login), `history`, `stats`, `words`, `about`, and a command to change the shortcut.

## Later

- Cleanup styles (light or polished), turning list formatting on or off, and a choice of cleanup model. These wait for a better model, or for time to fine-tune our own.
- Menu bar menu.
- Learning names by watching for fixes made in the text field after inserting. Left out because Yapper would be reading field contents.
- Text appearing directly in the field while talking.

## Release

- Signed and notarized, published on GitHub Releases with Homebrew. Not the App Store.
- Install numbers come from GitHub download counts.

## Still to decide

- The pill's design.
- The start and finish sounds: low-pitched, soft and calm.
- Signing: the Graduation Labs certificate and how to set it up.
