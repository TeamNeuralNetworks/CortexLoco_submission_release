# analysis_pls

Which behaviour does each neuron predict, and at what delay?

| File | Role |
|---|---|
| `csp_run_pls.m` | entry point: Dataset + params -> Results + tidy table |
| `csp_pls_design.m` | smoothed predictors, targets and the lag grid |
| `csp_pls_cv.m` | trial-contained, step-scaled cross-validation blocks |
| `csp_pls_lag_scan.m` | held-out EV for every neuron x behaviour x lag |
| `csp_pls_fit.m` | cross-validated PLS regression |
| `csp_pls2_analysis.m` | joint-output population and per-neuron all-lag models |
| `csp_pls_null.m` | segment-circular surrogate lag scans and corrected p-values |
| `csp_pls_null_statistics.m` | raw and joint max-statistic permutation inference |
| `csp_shift_matrix.m` | the time-shift primitive |
| `csp_pls_long_table.m` | tidy long form |
| `csp_run_event_kernel.m` | entry point for the event-kernel encoding model |
| `csp_event_kernel_design.m` | lagged event predictors and the neural response |
| `csp_event_kernel_predictors.m` | replicate each channel at every kernel tap |
| `csp_event_kernel_fit.m` | the fit and its unique/shared variance partition |
| `csp_event_kernel_null.m` | segment-circular surrogates for full and unique R2 |
| `csp_event_kernel_long_table.m` | tidy long form, one row per neuron x channel |

Draws nothing and writes only through `csp_write_results`; enforced by `tests/csp_test_layer_invariants.m`.

## Segment and trial boundaries

The Dataset retains a neural-only context around every observed behaviour segment. Neural filtering and lagging use that wider support, while targets are restricted to observed behaviour rows. No predictor crosses an ephys segment. Outer cross-validation defaults to fixed blocks exactly one median detected step long. `cv_unit='step'` instead holds out each complete detected step at its actual duration, including irregular ones. Neither mode joins trials or segments; `cv_unit='trial'` remains a stricter sensitivity mode.

## Lag convention

`shifted(t) = X(t + lag)`, so a **negative** lag makes the model use earlier neural samples to predict the current behaviour — the neuron **leads** the movement (preparatory / motor). A positive lag means it follows (sensory / reafferent).

## Component selection

A positive `n_components` tunes zero through that maximum. Zero is the training-fold mean, so neural noise is not forced into the model. Selection uses the same step-block folds. The optimal-lag model retains those original fold labels even though its predictor design is rebuilt per outer fold.

The old `cleanup` workflow used fixed 200-sample blocks. The current default replaces 200 with the recording's median detected step duration.

## PLS1 and PLS2 answer different questions

The original lag scan is retained as PLS1: every behaviour is predicted separately, so its EV and preferred lag have a behaviour-specific meaning. The additive PLS2 result predicts every selected behaviour jointly from shared latent components. Its response channels are z-scored on training-fold statistics, which is essential when angles, position, speed and acceleration have different units.

PLS2 returns output-specific EV and `joint_ev`, defined as their arithmetic mean. The percentages are never summed. Its per-neuron model enters all 41 lags simultaneously. Lag effect is the held-out EV lost after subtracting one lag's fitted contribution. Because adjacent lags are near-collinear, this is a distributed-model diagnostic, not unique variance and not a precise latency.

PLS2 is currently descriptive. The 200-shuffle max-statistic inference remains attached to the PLS1 single-neuron scan; no PLS2 p-value is written.

## The event-kernel model

During locomotion the four step channels follow one another in a near-fixed order, so a neuron locked to ONE event is mechanically correlated with all four at different lags. The lag scan cannot say which, so read its per-neuron output as "coupled to the step cycle at this delay", not as "encodes this specific event".

`csp_run_event_kernel` answers the second question by putting the collinearity where it belongs — among the predictors:

```
rate_n(t) = c_trial + sum_b sum_tau k_nb(tau) * event_b(t - tau)
```

All four channels compete for one neuron's rate, each with its own kernel. The answer comes out as a variance partition rather than a preprocessing choice:

| quantity | question |
|---|---|
| `ev_full` | is this neuron coupled to the step cycle at all? |
| `ev_single` | the gross association, inflated by the shared rhythm as a raw PLS EV is |
| `unique_ev` | `ev_full` minus the model without that channel |
| `shared_ev` | what the four explain jointly and none owns |

Every step contributes with full weight, nothing is rectified, and a dominant `shared_ev` is a finding — this gait is too regular to attribute that neuron to one event — rather than a small number with no explanation attached.

### Keep phase locking in mind

The model fits kernels in absolute time, so it **assumes a fixed latency**. A neuron locked to cycle phase has none — its delay stretches with cycle duration — and the large `shared_ev` the model returns for it is the right conclusion (no channel is its answer) reached for the wrong reason.

`csp_run_phase_dtw` flags the neurons locked to the DTW-warped step phase; read a channel attribution for those with that in mind. The partition is powered by cycle-duration variability: when durations barely vary it collapses, so report the spread (`cycle_duration_cv`, also returned by `csp_step_cycle_variability`) beside it.

### Three properties to keep in mind

**Trial is partialled out.** A neuron's mean rate drifts between source trials for reasons unrelated to gait, and a held-out trial's level is not knowable from the training trials. Each trial therefore gets its own intercept (both sides lose their per-trial mean), so every R2 here is a fraction of *within-trial* variance and is not comparable with a PLS EV, which runs in the opposite direction and predicts behaviour from neurons.

**The kernel window must not exceed one step cycle.** A channel's events recur every cycle, so `k(tau)` and `k(tau + cycle)` align to the same onsets. Fit wider and the kernels ring at the cycle period with a latency that is one arbitrary member of an alias family. `csp_event_kernel_design` measures the real period and warns. Aliasing confuses a channel with itself, never with another channel, so the partition survives it; only the latency reading does not.

**The partition is conditional on the half-width**, which is the assumed maximum response latency. A window a full cycle wide lets any single channel reproduce the whole cycle and squeezes unique variance toward zero — the conservative reading, and the default. `csp_demo_event_kernel` refits across half-widths and tabulates what moves; an assignment stable across that range is the one to report.

### Checking any of this

`csp_demo_synthetic_encoding` simulates a gait and six neurons whose answers are known in advance — three with a fixed latency after one event, two locked to cycle *phase* so that no channel is the correct answer, and one driven by nothing — then runs `csp_pls_lag_scan` and `csp_event_kernel_fit` on it unmodified, plus the phase/time gate, and prints what each concluded beside the truth. Two of the six are built as a deliberate tie: the same mean latency, one fixed and one phase-locked, separable only by the gate.

It also runs a rigid control containing no attributable information at all, where the right behaviour is to fail visibly, and reports its own failure modes rather than only its score.

```matlab
csp_run_event_kernel('m0023_s01_runway')    % the fit
csp_demo_event_kernel()                     % figures, sensitivity, and the PLS contrast
csp_demo_synthetic_encoding()               % the same three methods against ground truth
```

## Comparing with the PSTH

`csp_compare_psth_pls(plsResults, psthResults)` lines the two analyses up on the same neurons and behaviours -- PLS best lag against PSTH latency, PLS EV against PSTH peak |z|, with significance agreement when both nulls were computed. `csp_fig_psth_pls_compare` draws it.

## Nulls

`n_shuffle = 200` by default; resolution is 1/(n_shuffle+1). Set it explicitly to 0 for a fast descriptive run with no p-values. The null circularly shifts the raw multichannel target inside each behaviour segment, reapplies the production smoothing, and repeats the complete step-block lag scan. It preserves within-segment autocorrelation and gait-channel timing without moving samples between source trials.

Each dataset's inferential family is every neuron x behaviour pair. Raw pointwise p-values are retained as `p_value_raw`, but the primary `p_value` and all figures use a joint max-statistic null across that family. Thus `p_value` controls the family-wise error rate while respecting dependence among pairs.

### Why this is much faster than the cleanup branch

The per-neuron lag scan has one predictor at a time. For that design, one-component PLS is exactly ordinary least squares, so `csp_pls_lag_scan` solves every neuron x behaviour slope at one lag with a vectorized normal equation. Every surrogate still repeats all 41 held-out lag scans, and the null matches the reported peak-lag EV statistic; this is not a shortcut in its test.

It is nevertheless a smaller analysis than `cleanup/paper_pls_lag_analysis`. That workflow also ran joint multi-output all-lag PLS per neuron, several target variants, lag-attribution nulls, population-model nulls, and optional lag optimization. The current null does **not** provide p-values for the zero/optimal/all population bars and does not reproduce those omitted joint nulls. Population EV remains held-out descriptive output here.
