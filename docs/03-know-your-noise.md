# 03. Know your noise first

*All numbers here are **reported**: private lab notebook, not re-run for this repository.*

## What was believed

The first week of results rested on a fixed route of two three-minute segments and the note "identical runs differ by ±3 fps on the median". Options were judged on differences of a few fps.

## What an A/A evening showed

Five identical baseline runs in one evening gave medians of 32.7, 35.2, 26.9, 27.3 and 38.9 fps. The spread (about ±6) was larger than the effect of any option under test. The slow runs were the ones with under 1 GB of RAM free and heavy reads from the page file.

## The audit

An independent auditor (a separate AI agent) then recomputed everything from the result files. The notebook keeps the findings under a "corrections" heading:

- A "session locked at 30 fps", used to state a performance ceiling, was the title screen: zero minutes in play. The verdict was withdrawn.
- Route noise was ±6 fps, not ±3.
- The windowed area tour did not exercise the production configuration (smaller window, no frame generation, about half the GPU time per frame). Its numbers hold only as relative comparisons.
- Three "effects" (-1.6 fps, -2.9 fps and a filter setting) were inside the tour's variation, partly an order effect: the first tour after a real session runs slower. They became "no conclusion".

## What changed

- A window counts as play only at 300 or more draws a frame (`perflab/parse.py`; one test is named after the title-screen mistake).
- Tests run in the production configuration, on a copy of the current state, with a discarded warm-up and the baseline repeated between variants.
- "Under 2 fps is no difference" was written down before the next comparison.
- Resolution is stated per route:

| Route | Identical runs differ by |
|---|---|
| Original fixed route (2 x 3 min) | about ±6 fps on the median |
| 18-area windowed tour | 2.2 fps per area on average |
| Production-configuration tour | about 1.5 fps on the median, up to 7 on the worst 10% |
| Three indoor areas | about 1% |
| Whole 30-area soak | about 6% |

## Lesson

Run A/A before A/B, and have someone else redo the sums.
