# 01. A statistically null overclock

*All numbers here are **reported**: private lab notebook, not re-run for this repository. The card was replaced a week later, so the result describes the old card only.*

## Question

The GPU vendor's automatic tuning ran a 21-minute scan, marked the result "stable" and displayed "+62 MHz". Is that worth anything in this workload?

## What the figure meant

Reading the voltage/frequency curve from the driver showed that the tool does not apply one offset. It tilts the curve: +120 MHz at low voltages, falling to +15 MHz at the top. "+62" is the average over the curve. At the voltage the card runs at in this workload (1.031 V) the offset is +16 MHz: the clock under load went from 1845-1860 to 1860-1875 MHz, under 1%.

## Measurement

The same 30-area soak was run with the tuning off and on, one run each. The comparison (`perflab/compare.py` is its port) paired the areas on each area's median GPU time per frame.

| | Result |
|---|---|
| Areas paired | 22 of 30 |
| Mean difference in GPU time per frame | +0.3% |
| 95% bootstrap interval | -6% to +6.5% |
| Three most repeatable areas, ms per frame | 10.6 to 10.5, 10.5 to 10.5, 10.4 to 10.4 |
| Stability | no crash, no driver reset, 77 °C and 106 W at most |

## Decision

Recorded as "gain between 0 and 1%": not distinguishable from zero. The setting was left on (it had run stable), and the notebook does not count it as a gain.

## What this does not show

- One run per arm. The interval describes variation between areas, not between runs. Identical runs of this route differ by about 6%, so it could not have resolved a 1% effect anyway.
- The notebook does not say why 8 of the 30 areas did not pair.
- Three metrics were compared, with no multiple-comparison control.
- The curve was read with undocumented driver calls (script not included).

## Lesson

A vendor's headline figure can be an average over operating points the workload never visits. Find the operating point, then measure, and for small effects compare only the areas that repeat within about 1%.
