# 04. The cap that plays better

*All numbers here are **reported**: private lab notebook, not re-run here. Pacing comes from 5-second bucket counts, not per-frame times.*

## Problem

Streamed to a TV at 60 frames per second, the picture trembled, although the uncapped configuration had the higher frame rate.

## Measurement

With 2x frame generation on, the application reports every five seconds how far apart its frames reached the screen, in buckets. `perflab/pacing.py` adds them up over the play windows. For a 60 Hz stream the even cadence is one frame every 16.7 ms, so the share between 12 and 25 ms is the share shown at that pace. Under 12 ms means more than 60 a second, and the stream has to drop some, unevenly.

| | Uncapped (two runs) | 30 fps cap (one run) |
|---|---|---|
| Rendered fps, median | 35.3 and 35.6 | 29.8 |
| Worst 10% of windows | 27.5 and 26.4 | 27.2 |
| Frames reaching the stream per second | about 72 | 58 |
| Frames under 12 ms apart | 35-45% | not reported |
| Frames 12-25 ms apart | 55-64% | 96% |
| Late frames per minute | 6-8 | 4 |

The medians and the worst-10% figures are tied to the two uncapped runs. The pacing ranges (frames per second, the two shares and the late frames) are reported for the uncapped configuration without a run count.

A validation run of the adopted configuration gave a 29.9 fps median, 5 of 102 windows under 25 fps, 57.9 frames per second on screen and 96.8% of them 12-25 ms apart.

## Decision

The cap was adopted for the stream only. On the local 240 Hz monitor the application stays uncapped.

## A follow-up that failed

A "40 fps cap" was tried later and rejected: 37.9 fps median and 120 late frames per minute. The application's source later showed that a cap from 31 to 60 is treated as 60, so that run had never been a 40 cap.

## Caveats

- One or two runs per arm.
- A 30 fps base for frame generation has known costs: input still responds at 30, and interpolation artifacts are easier to see. Here it was a stability choice, because the card could not hold 60 rendered frames.

## Lesson

Optimize the metric the viewer experiences. Here that was the cadence at the display, and the configuration with the lower frame rate won.
