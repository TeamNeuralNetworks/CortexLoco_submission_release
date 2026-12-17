# statistics

Shared significance machinery, kept separate from the analyses because both use it and because it is the part a reviewer will scrutinise hardest. Every function here is pure: no I/O, no plotting, no global state.

| File | Purpose |
|---|---|
| `csp_block_cv.m` | simple fixed-width block helper |
| `csp_explained_variance.m` | held-out EV |
| `csp_group_circular_shift.m` | multichannel circular surrogates within intact segments |
| `csp_segment_filter.m` | causal filtering with state reset per segment |
| `csp_segment_support_mask.m` | complete kernel-plus-lag row eligibility |
| `csp_predictor_support_mask.m` | observed targets with complete wider ephys support |
| `csp_event_window_mask.m` | complete PSTH-window eligibility |
| `csp_group_cv.m` | balanced folds that keep arbitrary groups intact |
| `csp_compare_reliability.m` | reliability and delta-FR group comparisons (right vs left, catwalk vs ladder, first-step vs all steps), paired TOST + Bayes factor, counts quoted in the text. Takes a reference-layout table, no figures |
| `csp_peak_lag_summary.m` | best event and peak lag per neuron, right-limb anticipation counts, Brown-Forsythe / Fligner-Killeen / IQR and MAD ratio dispersion tests between tasks (port of the numbers of Lolipop.m). Takes a reference-layout table, no figures |
| `csp_phase_comparison.m` | runway-vs-ladder step-cycle comparisons on the frozen phase-binned firing-rate maps and reference table: stride modulation index, stride / phase / event locked sets and Venn regions, chi-square of the phase-locked share, locking-amplitude t-test, preferred-phase circular test (port of the numbers of Analysis_stride_mod.m and Analysis_phase_Lock6.m). Includes the neurons recorded in both tasks (phase locked in both / one / neither, runway-to-ladder preferred-phase shift) and returns the per-neuron z-scored and raw phase profiles the figures draw. No figures |
| `csp_circular_smooth.m` | moving average of each row of a phase profile with the ends of the cycle joined (display smoothing of the phase heatmaps and polar distributions) |
| `csp_circular_compare.m` | circular mean, resultant length and circular common-median test (Fisher 1995, port of circ_cmtest) of two angle samples |
| `csp_proportion_test.m` | two-proportion chi-square test (1 df, no continuity correction) as the manuscript scripts compute it |
| `csp_correlogram.m` | auto-/cross-correlogram of spike trains, 1 ms bins, counts identical to the manuscript loop |

## Temporal dependence

**Step-block primary CV.** Neural and kinematic time series are strongly autocorrelated. Primary PLS folds use trial-contained fixed blocks exactly one median detected step long. `cv_unit='step'` instead uses every complete detected step at its actual duration. Whole trials remain available through `cv_unit='trial'` as a sensitivity analysis.

**Segment-local circular surrogates.** Each segment is rotated independently, using one offset for all behaviour/event channels. This preserves the samples, autocorrelation, event intervals, and between-channel gait timing of every segment without transferring data between trials. The synthetic calibration in `tests/csp_test_statistical_nulls.m` measures false-positive rates under an explicit stationary null; it does not claim exchangeability for arbitrary nonstationary recordings.

## Note on EV

`csp_explained_variance` can return negative values, and does not clamp them: a model predicting held-out data worse than the observed mean genuinely scores below zero, and hiding that would misrepresent a failed fit as a weak one. A finite observation without a finite held-out prediction makes that EV `NaN`; incomplete prediction coverage is not scored on a favourable subset.
