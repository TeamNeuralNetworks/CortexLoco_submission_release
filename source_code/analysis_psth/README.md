# analysis_psth

Does a neuron fire at a particular moment of the gait cycle?

| File | Role |
|---|---|
| `csp_run_psth.m` | entry point: Dataset + params -> Results + tidy table |
| `csp_run_psth_cleanup_v2_compat.m` | cleanup_v2-compatible legacy PSTH mode |
| `csp_run_psth_bouts.m` | saved PSTH + Dataset -> lightweight quiet-bout artifact |
| `csp_psth_profile.m` | shared observed/surrogate estimation pipeline |
| `csp_psth_surrogate_events.m` | segment-local event-train surrogates |
| `csp_psth_long_table.m` | tidy long form |
| `csp_psth_quiet_bouts.m` | quiet-boundary selection and raw onset diagnostics |

Trial selection, NaN-segment splitting, step detection and binning happen once in the Dataset. This layer only aligns and summarises, and must not re-derive them.

An event is retained only when its complete PSTH window fits inside that segment's neural support. The Dataset stores neural context beyond both ends of the observed behaviour, so the current window retains edge events without joining spikes from two crossings. Observed and surrogate events use the same neural-support rule. The analysis errors, rather than silently dropping events, if a requested window exceeds the stored context.

Results go to `results/`, keyed by `dataset_id`. If you need cluster metadata alongside them, join against a cluster table — do not write into one. An analysis that mutates a table other analyses also read makes results order-dependent and untraceable.

## Modes

`csp_run_psth` accepts two explicit modes through `csp_params_psth`:

- `psth_mode = 'modern'` or `legacy_psth = false` is the scientific default on this branch.
- `psth_mode = 'legacy_cleanup_v2'` or `legacy_psth = true` routes through the cleanup_v2-compatible runner.

Both modes set `results.psth_mode`, and both return the standard PSTH Results schema so figure/statistics consumers stay mode-agnostic.

Example:

```matlab
modern = csp_run_psth('m0023_s01_runway', ...
	'params', csp_params_psth('n_shuffle', 0), 'save', false);

legacy = csp_run_psth('m0023_s01_runway', ...
	'params', csp_params_psth('legacy_psth', true, 'n_shuffle', 50), 'save', false);
```

## Null

The complete multichannel event train is circularly shifted independently inside each behaviour segment. One offset is shared across channels, preserving event counts, circular inter-event intervals, gait-channel timing, and source trial ownership. Observed and surrogate event trains use identical binning and Gaussian smoothing. `n_shuffle = 200` by default. Each surrogate is standardized against the other surrogates (leave-one-out), then inference maximises over time and uses a dataset-wide maximum across every neuron x event pair. Primary p-values therefore control family-wise error for the complete PSTH dataset.

## Normalization

The inferential normalization is unique:

- `results.psth_null_z` divides the rate by the circular-shift surrogate mean/SD, `z = (rate - nullMean)/nullStd`. This reproduces the earlier `EventLockedPSTH` statistic while testing whether firing is specific to the real gait phase. It is the inferential default and requires `n_shuffle > 0`.

`results.psth_z` is an explicit alias of `results.psth_null_z`. Baseline normalization is no longer part of the analysis; raw Hz remains available in `results.psth`.

## Quiet-bout onset diagnostic

The separate `psth_bouts` Results artifact identifies continuous low-body-speed intervals before the first requested event and after the last. Defaults require at least 1 s below the declared speed threshold and at most 0.5 s between quiet and the boundary event. The onset records retain raw spikes and foot positions for Fig. 20.

An anticipatory unit/event pair must have a positive, pre-zero peak and pass `results.significant` -- the main PSTH's own significance decision, whatever that means under the run's mode: dataset-wide max-statistic FWER under modern PSTH, an uncorrected peak-vs-percentile call under `legacy_cleanup_v2` (see `csp_psth_quiet_bouts.m`). The diamond in Fig. 20 is the latency estimated from the across-bout PSTH; the dots are raw spikes from the displayed bout. This is deliberately labelled a diagnostic rather than independent validation, because the PSTH used to select the unit includes the displayed bout.
