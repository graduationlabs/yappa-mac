# Choosing the cleanup model

What was tried in December 2026 ([issue #30](https://github.com/graduationlabs/yapper-mac/issues/30)), and what was chosen. The evaluation code and data are not in the repository.

## Decision

- Cleanup uses [S1-mini](https://huggingface.co/superwhisper/s1-mini) by Superwhisper, asked with `[Styling: semi-formal] [Structure: lists] [Context: general]`.
- "um", "uh" and "erm" are removed by a plain rule before the model.
- Long dictations are not split, except above about 1,000 tokens, the model's recommended limit.
- No model of our own for now.

## Test set

191 real recordings, transcribed by Parakeet: 151 from [VoiceArena's Dictation Dataset](https://huggingface.co/datasets/VoiceArena/Dictation_Dataset) (CC BY-NC 4.0, evaluation only) and 40 with "um" or "uh" from [DisfluencySpeech](https://huggingface.co/datasets/amaai-lab/DisfluencySpeech). The longest is 214 words. Run on an M4 Pro with 24 GB.

Two measures:

- **Judged errors, all 191:** Claude, an AI, read the transcript and the answer. *Critical* means content lost, a fact or meaning changed, a wrong self-correction, an answer to the dictation, or added text. *Minor* means a filler, repeat or correction left in, or a small slip.
- **Character errors, 143 held out:** distance from the intended text, ignoring punctuation and capitals. Too rigid on its own: it ranked a model with 10 critical errors close to one with 4.

## Judged models

| Model | Critical | Minor | Clean | Character errors | Lists kept, of 13 |
| --- | --- | --- | --- | --- | --- |
| No cleanup | 0 | 85 | 106 | 5.9% | 0 |
| Qwen3 1.7B | 2 | 55 | 134 | 5.1% | 0 |
| **S1-mini** | **4** | **26** | **161** | **3.1%** | **6** |
| Muesli 2B | 6 | 15 | 170 | 3.2% | 1 |
| Qwen 3.5 2B | 6 | 59 | 126 | 5.4% | 0 |
| Murmur 2B | 7 | 16 | 168 | 4.6% | 0 |
| Muesli 0.8B | 8 | 15 | 168 | 3.7% | 1 |
| Spokenly cleanup-1 | 8 | 29 | 154 | 4.2% | 0 |
| Tidy 0.6B | 9 | 19 | 163 | 3.4% | 0 |
| ScribeKey Fast | 10 | 27 | 154 | 3.5% | 8 |
| Gemma 4 E2B | 14 | 27 | 150 | 8.0% | 11 |
| Apple Foundation Models | 14 | 33 | 144 | 7.6% | 0 |
| Gemma 3 1B | 16 | 59 | 116 | 11.6% | 5 |
| Qwen 3.5 0.8B | 22 | 45 | 124 | 8.2% | 0 |

The general models (Qwen, Gemma, Apple) were each tried with several prompts; the table shows one per model. Apple's structured output and a shorter brief both did worse.

Model names were hidden while judging. ScribeKey Fast was judged in a second round, together with S1-mini again, which got the same 4 critical errors both times (25 and then 26 minor).

Qwen3 1.7B made the fewest critical errors by changing little, which left 55 answers with minor errors. Muesli 2B was the closest to S1-mini: more clean answers, but more critical errors and hardly any lists.

## Scored by characters only

| Model | Character errors |
| --- | --- |
| Talksify 0.8B | 3.7% |
| Sotto 350M | 4.7% |
| Sotto 350M, ScribeKey's tune | 4.9% |
| Handy Editor 350M | 5.6% |

Not run: Fluid Voice's Fluid-1 (the terms of its 0.8B MLX release forbid use outside FluidVoice), and kol-cleanup (its Core ML model did not compile in the Python tooling).

## S1-mini variants

| Variant | Critical | Minor | Clean |
| --- | --- | --- | --- |
| As it is | 4 | 26 | 161 |
| **Fillers removed first** | **4** | **25** | **162** |
| Split at 80 words | 5 | 27 | 159 |
| Split at 40 words | 5 | 30 | 156 |

Splitting at sentence ends made a self-correction come out wrong, changing a figure, added a word that was never said and was no faster. It did the same with fillers removed first.

## Fine-tuning

A LoRA fine-tune of Qwen 3.5 0.8B was started on [handy-dictation-editing](https://huggingface.co/datasets/MagicNoThief/handy-dictation-editing) plus generated list examples, and stopped early to try ready-made models first. No result. It remains the way to get styles and better lists if no model offers them.

## Limits

- A small test set, and the model was chosen on the same clips it was scored on.
- One AI judge; no human scoring.
- Nothing longer than 214 words was tested.

## Using S1-mini

It is Apache 2.0 with one more term: wherever it is used, it keeps the name "S1-mini" by "Superwhisper". At full precision the weights are 1.5 GB, and it used about 1.5 GB of memory, with a typical answer in 0.23 s. Smaller quantized builds were not tested.
