# Choosing the cleanup model

What was tried in December 2026 ([issue #30](https://github.com/graduationlabs/yappa-mac/issues/30)), and what was chosen. The evaluation code and data are not in the repository.

## Decision

- The recommended model is [S1-mini](https://huggingface.co/superwhisper/s1-mini) by Superwhisper, in its [8-bit MLX build](https://huggingface.co/mlx-community/S1-mini-MLX-8bit), asked with its model card's system prompt and the control line `[Styling: semi-formal] [Structure: lists] [Context: general]` ([the exact request](design.md#cleanup)).
- Apple's on-device model is the second choice, with the "lead" prompt. It needs no download, but made 10 critical errors to S1-mini's 4, and no lists.
- "um", "uh" and "erm" are removed by a plain rule before the model.
- Long dictations are not split, except above about 1,000 tokens, the model's recommended limit.
- No model of our own for now.

## Test set

191 real recordings, transcribed by Parakeet: 151 from [VoiceArena's Dictation Dataset](https://huggingface.co/datasets/VoiceArena/Dictation_Dataset) (CC BY-NC 4.0, evaluation only) and 40 with "um" or "uh" from [DisfluencySpeech](https://huggingface.co/datasets/amaai-lab/DisfluencySpeech). The longest is 214 words. Run on an M4 Pro with 24 GB.

Three measures:

- **Judged errors, all 191:** Claude, an AI, read the transcript and the answer. *Critical* means content lost, a fact or meaning changed, a wrong self-correction, an answer to the dictation, or added text. *Minor* means a filler, repeat or correction left in, or a small slip.
- **Character errors, 143 held out:** distance from the intended text, ignoring punctuation and capitals. Too rigid on its own: it ranked a model with 10 critical errors close to one with 4.
- **AMEND-adjacent, the 151 VoiceArena clips:** how many characters have to be fixed, using the prompt and arithmetic of VoiceArena's scorer. See below.

## AMEND-adjacent scores

VoiceArena scores its dataset with [AMEND](https://github.com/VoiceArenaAI/AMEND): a model makes the fewest edits that make an answer acceptable, and the score is the share of characters edited. **These are not AMEND scores**, so do not compare them with published ones.

| | AMEND | Here |
| --- | --- | --- |
| Judge model | Claude Opus 5.5, through OpenRouter | **Claude Sonnet 5.5**, through Claude Code |
| Effort | max | **high** |
| Calls | one per answer | one session for 482 distinct answers, and a second for the 33 new ones from the smaller builds |

The prompt and the character count are AMEND's own (commit `69c8b9d`). The judge saw the answers shuffled, without model names, and ran once.

| Model | Characters to fix | Needed no edit | Self-corrections left, of 30 | Lists made, of 18 |
| --- | --- | --- | --- | --- |
| **S1-mini** | **0.91%** | **56.3%** | **7** | **8** |
| No cleanup | 1.54% | 50.3% | 30 | 0 |
| Apple, "lead" prompt | 1.64% | 55.0% | 11 | 0 |
| Apple, "repeat" prompt | 1.98% | 54.3% | 28 | 0 |
| VoiceInk Refine Mini, fillers removed | 2.09% | 53.6% | 1 | 10 |
| VoiceInk Refine Mini | 2.76% | 53.0% | 1 | 11 |
| Apple, "cleanup" prompt | 6.67% | 53.0% | 19 | 0 |

- The first two columns are the scorer's. The last two were counted by a script, because the scorer ignores list formatting and does not count a self-correction left in. That is why no cleanup at all ranks second.
- S1-mini gave the same answer with and without the filler rule on all 151 clips. These clips hardly test fillers.
- S1-mini stayed ahead of every other row when the clips were resampled (95% interval). This does not cover how much the judge varies.
- Half of VoiceInk Refine Mini's edits come from one clip, where it answered the dictation. Most of the edits for Apple's "cleanup" prompt come from seven large failures.

## Judged models

| Model | Critical | Minor | Clean | Character errors | Lists kept, of 13 |
| --- | --- | --- | --- | --- | --- |
| No cleanup | 0 | 85 | 106 | 5.9% | 0 |
| Qwen3 1.7B | 2 | 55 | 134 | 5.1% | 0 |
| Apple, "repeat" prompt | 2 | 55 | 134 | 6.0% | 0 |
| **S1-mini** | **4** | **26** | **161** | **3.1%** | **6** |
| Muesli 2B | 6 | 15 | 170 | 3.2% | 1 |
| Qwen 3.5 2B | 6 | 59 | 126 | 5.4% | 0 |
| Murmur 2B | 7 | 16 | 168 | 4.6% | 0 |
| Muesli 0.8B | 8 | 15 | 168 | 3.7% | 1 |
| Spokenly cleanup-1 | 8 | 29 | 154 | 4.2% | 0 |
| Tidy 0.6B | 9 | 19 | 163 | 3.4% | 0 |
| ScribeKey Fast | 10 | 27 | 154 | 3.5% | 8 |
| Apple, "lead" prompt | 10 | 44 | 137 | 4.8% | 0 |
| Gemma 4 E2B | 14 | 27 | 150 | 8.0% | 11 |
| Apple, "cleanup" prompt | 14 | 33 | 144 | 7.6% | 0 |
| Gemma 3 1B | 16 | 59 | 116 | 11.6% | 5 |
| VoiceInk Refine Mini, fillers removed | 22 | 36 | 133 | 4.3% | 8 |
| Qwen 3.5 0.8B | 22 | 45 | 124 | 8.2% | 0 |
| VoiceInk Refine Mini | 23 | 40 | 128 | 4.6% | 8 |

The general models (Qwen, Gemma, Apple) were each tried with several prompts. The table shows one per model, and three for Apple. Apple's structured output and a shorter brief both did worse.

Model names were hidden while judging. ScribeKey Fast was judged in a second round, together with S1-mini again, which got the same 4 critical errors both times (25 and then 26 minor).

Qwen3 1.7B and Apple's "repeat" prompt made the fewest critical errors by changing little, which left 55 answers each with minor errors. Muesli 2B was the closest to S1-mini: more clean answers, but more critical errors and hardly any lists.

## Scored by characters only

| Model | Character errors |
| --- | --- |
| Talksify 0.8B | 3.7% |
| Sotto 350M | 4.7% |
| Sotto 350M, ScribeKey's tune | 4.9% |
| Handy Editor 350M | 5.6% |
| Apple, "quoted" prompt | 6.2% |
| Apple, "proofread" prompt | 6.5% |
| Apple, "guide" prompt | 20.0% |

Not run: Fluid Voice's Fluid-1 (the terms of its 0.8B MLX release forbid use outside FluidVoice), VoiceInk Refine V1 (licensed for use in VoiceInk only), and kol-cleanup (its Core ML model did not compile in the Python tooling).

## S1-mini variants

| Variant | Critical | Minor | Clean |
| --- | --- | --- | --- |
| As it is | 4 | 26 | 161 |
| **Fillers removed first** | **4** | **25** | **162** |
| Split at 80 words | 5 | 27 | 159 |
| Split at 40 words | 5 | 30 | 156 |

Splitting at sentence ends made a self-correction come out wrong, changing a figure, added a word that was never said and was no faster. It did the same with fillers removed first.

## Smaller builds of S1-mini

The tables above are for the full-size build. mlx-community's quantized builds were run on the same 191 recordings, with fillers removed first.

| | Full size | **8-bit** | 4-bit |
| --- | --- | --- | --- |
| Download | 1.5 GB | **645 MB** | 347 MB |
| Memory | 1.57 GB | **0.98 GB** | 0.65 GB |
| Typical answer | 0.23 s | **0.16 s** | 0.16 s |
| Answers unlike full size, of 191 | | **8** | 62 |
| Critical errors, of 191 | 4 | **5** | 10 |
| Minor errors, of 191 | 25 | **25** | 28 |
| Characters to fix, AMEND-adjacent | 0.91% | **0.98%** | 1.09% |
| Needed no edit, of 151 | 85 | **84** | 82 |
| Self-corrections left, of 30 | 7 | **7** | 9 |
| Lists made, of 18 | 8 | **9** | 4 |

- **8-bit is used.** Its one new critical error is a dropped closing sentence.
- **4-bit is not.** It changed "1710" to "170", swapped two figures in a budget note, lost half a sentence, and on one recording repeated a phrase until the output limit.
- The AMEND-adjacent score hides most of that: the repeating answer is not among its clips, and wrong digits barely move a character count.

## Choosing the Apple prompt

"lead" was chosen for the best AMEND-adjacent score of Apple's prompts and for resolving self-corrections. "repeat" made fewer critical errors, 2 to 10, but changes little: it left 28 of 30 self-corrections in. Apple's prompts were tested without the filler rule.

## Fine-tuning

A LoRA fine-tune of Qwen 3.5 0.8B was started on [handy-dictation-editing](https://huggingface.co/datasets/MagicNoThief/handy-dictation-editing) plus generated list examples, and stopped early to try ready-made models first. No result. It remains the way to get styles and better lists if no model offers them.

## Limits

- A small test set, and the model was chosen on the same clips it was scored on.
- All judging was done by AI; no human scoring, and no official AMEND run.
- Nothing longer than 214 words was tested.

## Using S1-mini

It is Apache 2.0 with one more term: wherever it is used, it keeps the name "S1-mini" by "Superwhisper". The 8-bit build is a community conversion, not Superwhisper's own, so the app pins its revision. Superwhisper's own small build is a GGUF, which needs llama.cpp and was not tested.
