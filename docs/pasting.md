# Pasting: what Yappa can and cannot tell

Yappa inserts text by pasting it, then puts your earlier clipboard back. That is only safe if the words arrived. This page records what was measured, what is still unknown and what was decided.

## How Yappa decides

1. **What has the keyboard**, as macOS reports it. A password field is refused. Finder without a text box, and controls such as buttons, only get a copy.
2. **Whether the words were read** after Command-V. Yappa hands them over only when asked. Read means the earlier clipboard is put back; not read means the words stay.

## Measured on 2026-12-13

macOS 27.2.1. Each case was run one to three times, with a throwaway browser profile.

| Where | Says what has the keyboard | Read with no text box |
| --- | --- | --- |
| A test window with a text field, button and list | Yes | No |
| Zen 1.26b (Firefox-based) | Only "a window", even in a text box | No for a button, an empty page or a page that ignores the paste. A focused link: once in three tries |
| Chrome 159 | No | Yes: a link, a button, and a page that ignores the paste |
| Finder | Not measured | Yes, so it has a rule of its own |

Confirmed by hand: Finder with no text box open, and VS Code with no text box focused, leave the words on the clipboard.

Also confirmed by hand: Control+Command+V works in Messages, in VS Code and its terminal, and in Safari, and a password field in Safari is refused.

Not tested: Safari with no text box, terminals other than VS Code's, other chat apps, an empty page in Chrome, and the everyday Zen profile.

In Chrome, then, a dictation with no text box says "Inserted" and the clipboard is put back.

## Decided

Keep the pasting as it is, and add a shortcut that pastes the last dictation again (Control+Command+V). Yappa holds the words itself, so this works whatever an app reads or reports.

Not chosen:

- **A list of apps or of controls.** It has to be kept up to date, and fails silently for anything missing.
- **Never putting the clipboard back where macOS reports nothing.** It would fix the message in Chrome, but every dictation there would replace the clipboard.

## Sources

- [Clipboard API](https://www.w3.org/TR/clipboard-apis/): a paste event fires even where nothing can be typed.
- [Firefox's DataTransfer.cpp](https://github.com/mozilla-firefox/firefox/blob/main/dom/events/DataTransfer.cpp): pasted data "will only be retrieved when needed".
- [VoiceInk issue 1088](https://github.com/Beingpax/VoiceInk/issues/1088): a request to keep the words when there is no field.
- [FluidVoice](https://github.com/altic-dev/FluidVoice): has "Paste Last Transcription".
- [Wispr Flow's help](https://docs.wisprflow.ai/articles/7971211038-fix-text-not-pasting-after-dictation): the same action, on Control+Command+V.
