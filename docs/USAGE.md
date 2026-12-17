# Usage — every feature, with runnable examples

Everything you can run: load data, look at it, fit the three analyses, test them, compare them, and draw the figures. Copy the blocks and change the dataset id.

Each section follows the same shape:

1. **the simple case** — one dataset, `'save', false`, output assigned to a variable, and the figure that goes with it;
2. **the real case** — custom channels, a permutation null, statistics;
3. **the group case** — every dataset pooled.

`'save', false` is written explicitly throughout. These are demonstrations, and a demonstration has no business writing into the Results tree next to the runs that back the paper. Drop it when you mean to keep the output.

Once per MATLAB session, from the project root:

```matlab
run('csp_startup')
```

Two datasets are used as examples throughout. Mouse 0023 session 01 is Runway-only, so the valid mouse-0023 Ladder example is session 03:

```matlab
D = 'm0023_s03_ladder';     % 30 neurons, 15 used trials — the main visual example
E = 'm0031_s02_ladder';     % 8 neurons — deliberately a hard case
```

Every visual block below has a collapsible generated example. Rebuild all 18 screenshots with `csp_regenerate_usage_figures()`; blocks that only print IDs, tables, fields, or test status intentionally remain text-only.

```matlab
csp_regenerate_usage_figures();                     % compute missing artifacts, 20 shuffles
csp_regenerate_usage_figures('recompute', false);  % redraw from matching artifacts
% csp_regenerate_usage_figures('n_shuffle', 200);  % publication-strength examples
```

---

## Contents

1. [Check the wiring](#1-check-the-wiring)
2. [What exists](#2-what-exists)
3. [Load a dataset](#3-load-a-dataset)
4. [Behaviours, by name](#4-behaviours-by-name)
5. [Look at the raw data](#5-look-at-the-raw-data)
6. [Steps](#6-steps)
7. [Segment boundaries](#7-segment-boundaries)
8. [PSTH — firing locked to step onsets](#8-psth--firing-locked-to-step-onsets)
9. [PLS — which behaviour, at what delay](#9-pls--which-behaviour-at-what-delay)
10. [Phase — where in the cycle](#10-phase--where-in-the-cycle)
11. [Which event, not just which delay](#11-which-event-not-just-which-delay)
12. [Compare the analyses](#12-compare-the-analyses)
13. [Compare neurons across datasets](#13-compare-neurons-across-datasets)
14. [Figures and the paper manifest](#14-figures-and-the-paper-manifest)
15. [Everything at once](#15-everything-at-once)
16. [Reading the results honestly](#16-reading-the-results-honestly)
17. [Cheat sheet](#17-cheat-sheet)

---

## 1. Check the wiring

Cheapest first. Stop at the first one that surprises you.

```matlab
csp_test_registry()             % 16 checks on the identifier scheme
csp_test_layer_invariants()     % the compute/figure boundary
csp_test_segment_boundaries()   % segment / PSTH / PLS edge isolation
csp_test_statistical_nulls()    % false-positive rates of both nulls
```

All print `PASS`. If the registry test fails, nothing below is meaningful.

To run every step of this document end to end:

```matlab
csp_walkthrough()                       % ~35 s, one dataset, figures shown
csp_walkthrough('group', true)          % + pooled across runway datasets
csp_walkthrough('close', true)          % required in -batch runs
```

---

## 2. What exists

Recordings are named by mouse and session, never by position in a list.

```
recording_id = m0023_s01              mouse 0023, session 01
dataset_id   = m0023_s01_runway       + the condition = one unit of analysis
```

```matlab
R = csp_recordings();          % 9 recordings
T = csp_list_datasets();       % the 13 (recording x condition) units of analysis
csp_list_datasets('ladder')
```

There is no "animal 5". Slot numbering was ambiguous: slot 5 meant mouse 0023 session **01** under runway but session **03** under ladder — two different recordings under one label.

---

## 3. Load a dataset

### Simple

```matlab
ds = csp_load_dataset(D);

numel(ds.time)              % behaviour + neural-context bins
nnz(ds.segment_id > 0)      % observed behaviour bins only
ds.sr                       % 100 Hz
numel(ds.cluster_ids)       % neurons
ds.trials_requested
ds.trials_used              % should differ only where you expect
ds.trials_missing           % declared absences only
ds.provenance.code_sha
```

The first call builds from raw source (~10–30 s) and caches one canonical `dataset.mat` under `<data_root>/results/data/datasets/<dataset_id>/`; later calls are instant.

`trials_used` shorter than `trials_requested` is not automatically wrong — a trial with no detected steps contributes nothing. It *is* worth understanding before trusting anything downstream.

Every valid crossing is surrounded by neural-only context: behaviour is `NaN` there, events are zero, and `ephys_segment_id` marks the correctly timestamped spike support. Time-domain figures shade those rows grey with a white separator at the join between independent source blocks.

### Custom parameters

The extracted Dataset layer is one canonical file per `dataset_id`. If you want to compare a non-default Dataset build, do it ad hoc with `save=false` instead of creating a second persisted Dataset variant:

```matlab
p  = csp_params_dataset('spike_count_bin_size', 0.02);
ds = csp_build_dataset(D, 'params', p, 'save', false);

ds = csp_build_dataset(D, 'rebuild', true);    % refresh the canonical saved Dataset
```

### Group

```matlab
for d = csp_list_datasets().dataset_id'
    ds = csp_load_dataset(d{1});
    fprintf('%-20s %3d neurons, %2d trials\n', ...
        ds.dataset_id, numel(ds.cluster_ids), numel(ds.trials_used));
end
```

---

## 4. Behaviours, by name

### Simple

```matlab
csp_behaviour(D)                                       % list every valid name
beh = csp_behaviour(D, 'left_ankle_x_norm');           % one channel
csp_behaviour(D, 'left_foot_*_norm', 'render', true);  % and plot it
```

`beh.targets` is time × channels; `beh.target_labels` names the columns.

### The grammar

```matlab
beh = csp_behaviour(D, {'left_foot_x','right_foot_x'});   % separate columns
beh = csp_behaviour(D, 'left_ankle_x_norm[velocity]');    % its derivative
beh = csp_behaviour(D, 'left_ankle_*_norm');              % x/y/z -> 3-D speed
beh = csp_behaviour(D, 'left_ankle_*_norm[angle]');       % 3-D joint angle
beh = csp_behaviour(D, '**[angle]');                      % 14 joint angles
beh = csp_behaviour(D, '**');                             % 96 = 92 signals + 4 events
```

| You type | You get |
|---|---|
| `left_ankle_x` | that exact channel (never the `_norm` version) |
| `left_ankle_x_norm` | the body-referenced version |
| `name[velocity]` / `[acceleration]` | its derivative |
| `left_ankle_*` | x, y, z pooled into one 3-D speed |
| `left_ankle_*_norm[angle]` | the joint's 3-D angle (ankle / knee / hip only) |
| `**[angle]` | every valid joint-angle channel |
| `{a, b, c}` | each term kept as its own column |
| `**` | every signal plus every step event |

Metrics: `position`, `velocity`, `acceleration`, `speed`, `angle`.

The same grammar drives `csp_params_pls('behaviour_spec', ...)`, so anything you can load you can also predict.

### Group

```matlab
beh = csp_behaviour(D, {'left_foot_x_norm','right_foot_x_norm','R swing','L swing'});
csp_plot_behaviour(beh)
```

<details> <summary>Generated example — named continuous and event channels</summary>

![Named behaviour channels](assets/usage/m0023_s03_ladder/behaviour_channels.png)

</details>

Event channels are drawn as tick rasters, not traces.

---

## 5. Look at the raw data

```matlab
% One crossing, one leg, sagittal — the clearest view of a stride.
csp_plot_stick_diagram(D, 'crossing', 1, 'legs', 'right', 'view', 'xz')
csp_plot_stick_diagram(D, 'crossing', 1:3, 'legs', 'right')   % compare three
csp_plot_stick_diagram(D, 'trial', 3)                         % that trial's crossings
csp_plot_stick_diagram(D, 'legs', 'left', 'dt', 0.08, 'view', 'xy')

csp_plot_raster(D)                                      % ordered by spike count
csp_plot_raster(D, 'show_rate', true, 'events', true)   % + rates + step onsets
csp_plot_raster(D, 'max_neurons', 10, 'xlim', [0 15])   % zoom in
csp_plot_raster(E)                                      % the sparse recording
```

<details> <summary>Generated examples — marker geometry and neural activity</summary>

![Right-leg stick diagram](assets/usage/m0023_s03_ladder/stick_diagram.png)

![Spike raster with firing rate and step onsets](assets/usage/m0023_s03_ladder/spike_raster.png)

</details>

One panel per **crossing** — one continuous traverse, one `segment_map` entry — not per trial. A trial can contain several, and drawing two in one axes overlays them into a tangle that looks like a tracking failure.

Poses run light → dark through time, so the direction of travel should be obvious. If the skeleton looks scrambled, suspect the marker channels before the plotting.

Every multi-panel time-axis figure links its axes, so zooming one moves them all.

---

## 6. Steps

Swing and stance onsets for both hindlimbs are detected while the Dataset is built and exposed as four event channels. Everything downstream is locked to them, so this is the check that matters most.

```matlab
csp_plot_steps(D)
csp_plot_steps(D, 'xlim', [0 15])       % zoom until you can count them
```

<details> <summary>Generated example — detected swing and stance onsets</summary>

![Step detection](assets/usage/m0023_s03_ladder/step_detection.png)

</details>

If detection looks wrong, thresholds are in `config/csp_params_dataset.m` (`step_peak_prominence`, `step_peak_min_distance`), per-trial exceptions go in `config/csp_recording_registry.m`, then rebuild with `'rebuild', true`.

### Steps at the end of a crossing

Swings and stances are built from alternating peaks and troughs, and each needs the *next* extremum to close it. The final trough of a crossing has no successor, so without help the last stride was detected and then discarded — about 22% of visible step cycles on `m0023_s01_runway`, 1–2 per crossing, all at the tail. Those are the decelerating strides, so the loss was systematic, not random.

`include_edge_steps` (default **true**) closes that final swing/stance. To see the difference:

```matlab
edgeExample = 'm0023_s01_runway';
old = csp_build_dataset(edgeExample, 'params', csp_params_dataset('include_edge_steps', false), 'save', false);
new = csp_load_dataset(edgeExample);
[sum(old.event_matrix(:) > 0), sum(new.event_matrix(:) > 0)]
```

---

## 7. Segment boundaries

```matlab
[fig, diagnostic] = csp_plot_boundary_diagnostic(D);
csp_plot_boundary_diagnostic(D, 'trials', [1 2]);
csp_plot_boundary_diagnostic(D, 'segments', 4:6);
```

<details> <summary>Generated example — retained behavior, neural context, and PSTH windows</summary>

![Segment-boundary diagnostic](assets/usage/m0023_s03_ladder/segment_boundaries.png)

</details>

Top panel: observed behaviour in alternating colours, neural-only context in grey. Middle: a spike raster over the exact rows PLS can use. Bottom: which event onsets survive the PSTH window. White separators mark concatenation points between independent source segments.

`diagnostic` holds the plotted masks and the accounting tables. The executable version of the same checks is `csp_test_segment_boundaries(D)`.

---

## 8. PSTH — firing locked to step onsets

*Does a neuron fire at a particular moment of the gait cycle?*

### Simple

```matlab
[results, longTable] = csp_run_psth(D, 'save', false);

size(results.psth)         % neurons x events x time bins, Hz
results.psth_null_z        % gait-preserving surrogate standardization
results.psth_z             % compatibility alias; kind in psth_z_kind
results.psth_mode          % 'modern' or 'legacy_cleanup_v2'
results.n_events           % onsets per event channel
results.time_ms([1 end])   % window, ms

csp_fig_psth_heatmap(results)     % Fig. 3G: all neurons, one panel per event
csp_fig_psth_peak_grid(results)   % Fig. 3E: peak |z| grid, with lag written in each cell
csp_fig_psth_lag_structure(results) % Fig. 3G: connected per-cluster peak lags
csp_fig_neuron_psth(results)      % Fig. 3A: one tile per neuron
csp_fig_neuron_raster(results)    % Fig. 3A: raster + PSTH, best neuron
```

<details> <summary>Generated PSTH examples</summary>

![PSTH heatmap](assets/usage/m0023_s03_ladder/psth_heatmap.png)

![PSTH peak grid](assets/usage/m0023_s03_ladder/psth_peak_grid.png)

![PSTH lag structure](assets/usage/m0023_s03_ladder/psth_lag_structure.png)

</details>

Or fit and draw in one call:

```matlab
results = csp_run_psth(D, 'save', false, 'render', true);
```

`'render'` hands the finished results to `csp_show`, which reads the manifest and calls exactly those `csp_fig_*` functions. The same call works on a result loaded from disk — `csp_show(csp_load_artifact(path))` — so no figure ever depends on having just run the fit, which is what keeps the compute/draw boundary real. Draw one panel with `csp_show(results, 'only', 'fig03a_psth_neuron_traces')`.

Two PSTH summaries that are easy to miss:

```matlab
csp_show(results, 'only', 'fig03e_psth_peak_grid')
csp_show(results, 'only', 'fig03g_psth_lag_summary')
```

`fig03e_psth_peak_grid` is the compact summary table: colour is peak `|z|`, bold text marks significant pairs, and each cell prints both the value and the lag. `fig03g_psth_lag_summary` is the original connected dot plot across the four events, which is the quickest way to see whether a neuron is just walking through the gait order.

### Explicit PSTH mode

The PSTH mode is always explicit in the params and in `results.psth_mode`:

```matlab
modern = csp_run_psth(D, 'params', csp_params_psth('n_shuffle', 0), 'save', false);
legacy = csp_run_psth(D, 'params', csp_params_psth('legacy_psth', true, 'n_shuffle', 50), ...
    'save', false);

modern.psth_mode
legacy.psth_mode
```

`'modern'` is the current max-statistic FWER pipeline. `'legacy_cleanup_v2'` routes through the cleanup_v2-compatible runner but returns the same broad Results schema, so the same figure and comparison functions can read it.

### With a null

```matlab
p = csp_params_psth();     % 200 shuffles and corrected null inference by default
results = csp_run_psth(D, 'params', p, 'save', false);

results.null.computed
results.null.p_value           % dataset-wide max-statistic FWER p-values
results.null.threshold_z       % matching corrected display threshold
```

Legacy cleanup_v2-compatible PSTH:

```matlab
p = csp_params_psth('legacy_psth', true, 'n_shuffle', 200);
results = csp_run_psth(D, 'params', p, 'save', false);

results.psth_mode
results.null.correction
```

Surrogates preserve each event train and shift the spikes, so the null keeps the gait structure and destroys only the spike–event alignment. p-value resolution is 1/(n_shuffle+1); use 200–1000 for anything published.

### Group

```matlab
T = [];
for d = csp_list_datasets('runway').dataset_id'
    [~, L] = csp_run_psth(d{1}, 'save', false);
    T = [T; L];
end
height(T)
groupsummary(T(T.is_peak, :), 'event', 'median', 'time_ms')
```

---

## 9. PLS — which behaviour, at what delay

*Does the neuron lead the movement or follow it?*

### Simple

```matlab
[results, longTable] = csp_run_pls(D, 'save', false);

results.population         % zero_lag / optimal_lag / all_lag held-out EV
results.best_lag_ms        % neurons x behaviours
results.best_ev            % neurons x behaviours
results.pls2.population    % joint-output zero / optimal / all-lag EV
results.pls2.per_neuron    % all-lag joint models, one per neuron

csp_fig_population_ev(results)      % Fig. 5S3A: the three population models
csp_fig_lag_curves(results)         % Fig. 5D: EV against lag, per neuron
csp_fig_population_map(results)     % Fig. 5D: preferred lag vs peak EV
csp_fig_lag_heatmap(results)        % Fig. 5S1C: EV across neurons and lags
```

<details> <summary>Generated onset-PLS examples</summary>

![Population onset PLS](assets/usage/m0023_s03_ladder/pls_population_ev.png)

![Onset PLS lag heatmap](assets/usage/m0023_s03_ladder/pls_lag_heatmap.png)

</details>

**Lag convention.** Negative = the neuron **leads** the movement (preparatory / motor). Positive = it **follows** (sensory / reafferent).

Three population models are fitted: `zero_lag_ev` (instantaneous only), `optimal_lag_ev` (each neuron at its own best lag), `all_lag_ev` (every lag of every neuron). The zero → optimal gap measures how much delay matters; the optimal → all gap says whether one lag per neuron is enough.

**Two fitted levels, never a third.** PLS2 (`csp_pls2_analysis`) is the sole PLS analysis in this pipeline, and every fit at every level predicts **all** behaviour channels jointly — there is no model restricted to one behaviour:
- **Global / population.** All neurons enter as predictors together, against the full behaviour matrix `Y`, at zero-lag / optimal-lag / all-lag. Purely descriptive — `results.population` / `results.pls2.population` has **no null and no significance test** at this level.
- **Per-neuron.** One neuron's own lagged predictor bank (every lag of that neuron, all `nLags`) enters alone, still against the full `Y`. This is the **only** level a null is computed for.

A behaviour is never singled out by fitting it alone. Instead, behaviour-specific numbers are read back out of the joint fit: `ev(n,b)` is neuron `n`'s held-out EV on output column `b`; `preferred(n) = argmax_b ev(n,b)`. The per-behaviour lag (`best_lag_ms`) comes from `lag_effect`, an **attribution inside the fitted model** — the drop in held-out EV on behaviour `b` after subtracting one lag's fitted contribution from the joint per-neuron prediction — not a separate one-lag, one-behaviour fit. Do not add EV percentages across outputs.

**What "significant" means.** `csp_pls2_null` refits the *same* per-neuron joint model (all lags, all behaviours) on 200 (default) segment-circular-shift surrogates of `Y`, with each neuron's component count fixed at its observed value so a shuffle isn't re-tuned. `p_value(n, b)` is how extreme the observed `ev(n, b)` is against that neuron × behaviour's surrogate distribution; "significant" = `p_value(n, b) < alpha` (default 0.05), FWER-corrected by default (max-statistic over the whole neuron × behaviour family; `'raw'` for uncorrected). The surrogate p-values below apply only to this per-neuron level — the population EVs above are never null-tested.

**Fig. 5D versus Fig. 5S1B applies that rule differently.** `csp_fig_population_map` (Fig. 5D) plots one dot per neuron at its *preferred* (highest-EV) behaviour, and only if **that preferred cell itself** clears the null: `p_value(n, preferred(n)) < 0.05`. `csp_fig_neuron_roster` (Fig. 5S1B) instead draws a marker for **every** (neuron, behaviour) pair that is individually significant, whether or not it is that neuron's preferred one. So a neuron whose best-EV channel misses the null while a weaker channel clears it shows up in Fig. 5S1B but is dropped entirely from Fig. 5D — confirmed on the 2026-08-25 runway run (`m0022_s01_runway` cluster 71: preferred R stance p=0.18, not significant; L stance is) — Fig. 5D's runway count is 52 against Fig. 5S1B's 53. Neither is wrong; Fig. 5D asks "is the neuron's strongest response real", Fig. 5S1B asks "is the neuron locked to anything at all". This same any-channel rule is what `csp_fig_group_pie`'s "preferred channel" pie uses, so it agrees with Fig. 5S1B's count, not Fig. 5D's. See the docstrings of all three functions for the full worked case, and `csp_fig_kinematic_group_map` for how the group-averaged version (used for both the kinematics and onset group maps) only pools neurons that pass Fig. 5D's stricter, own-preferred-channel rule.

### Custom targets and a null

```matlab
% Predict continuous kinematics instead of the step events.
p = csp_params_pls('behaviour_spec', {'left_foot_x_norm','right_foot_x_norm'});
results = csp_run_pls(D, 'params', p, 'save', false);

% Publication-grade null.
p = csp_params_pls('n_shuffle', 200);
results = csp_run_pls(D, 'params', p, 'save', false);

results.null.p_value_fwer   % max-statistic, controls the whole family
results.null.p_value_raw    % uncorrected, for looking only
nnz(results.null.p_value_fwer < 0.05)
```

<details> <summary>Generated example — the continuous-kinematic target preset</summary>

![Continuous-kinematic population PLS](assets/usage/m0023_s03_ladder/kinematic_population_ev.png)

</details>

The FWER correction is a max-statistic over every neuron × behaviour × lag at once. On populations of 8–20 neurons that is severe, and it is common for a dataset to show clear structure with zero cells surviving it. Look at `p_value_raw` to understand what happened; report `p_value_fwer`.

Surrogates are circularly shifted **within each segment**, so a shift never moves a spike across a crossing boundary.

### Group

```matlab
T = [];
for d = csp_list_datasets('runway').dataset_id'
    [~, L] = csp_run_pls(d{1}, 'save', false);
    T = [T; L];
end

peaks = T(T.is_peak & T.is_preferred, :);      % one row per neuron
height(peaks)
groupsummary(peaks, 'behaviour', {'median','mean'}, 'lag_ms')
fprintf('lead %d | follow %d | simultaneous %d\n', ...
    sum(peaks.lag_ms < 0), sum(peaks.lag_ms > 0), sum(peaks.lag_ms == 0));
```

On the seven runway datasets this gives 100 neurons, ~68 leading and ~30 following, with median preferred lags between −180 and −70 ms.

Same mouse, both conditions:

```matlab
Tb = [];
for d = {'m0031_s02_runway','m0031_s02_ladder'}
    [~, L] = csp_run_pls(d{1}, 'save', false);
    Tb = [Tb; L];
end
groupsummary(Tb(Tb.is_peak & Tb.is_preferred, :), 'condition', 'median', 'lag_ms')
```

That tidy table is why there is no separate group-analysis pipeline: pooling across animals is a `groupsummary` over concatenated tables.

---

## 10. Phase locking — where in the cycle

*Is the neuron's firing tied to one point of the step cycle, whatever the stride speed?*

Each right-limb step, from swing onset to the end of stance, is warped onto a reference step by dynamic time warping, so strides of different duration share one phase axis. A neuron is phase locked when its spikes cluster at one phase more than a time-preserving shuffle of the same spikes does. This is the analysis the manuscript reports.

### Simple

```matlab
[results, longTable] = csp_run_phase_dtw(D, 'save', false);

results.n_steps                  % right-limb steps used
results.cycle_duration_cv        % how variable the stride timing was
sum(results.phase_locked)        % neurons with p < 0.05
results.locking, results.p_value, results.preferred_phase
```

It needs a Dataset that carries the per-step traces (`ds.cleanup_v2_legacy.step_traces`); rebuild an older one with `csp_build_dataset('<id>', 'rebuild', true)`. The warping reference (`mean_all_step_per_task_warped.mat`) is a frozen input under `results/`.

**Known difference.** The warping reference was averaged from an earlier step selection than the one analysed: the pause and recording-edge steps were re-selected afterwards, and that selection feeds the phase- and event-locking but not the mean step. The pipeline therefore uses the frozen reference rather than rebuilding it from the current Datasets. This is stated by the authors, not verified, and is to be corrected if a review asks for it. Against the manuscript's frozen table the locking results agree (same classification for all 170 neurons).

### Custom

```matlab
p = csp_params_phase_dtw('n_shuffle', 200);   % fewer shuffles for a quick look
results = csp_run_phase_dtw(D, 'params', p, 'save', false);
```

`csp_step_cycle_variability(ds)` returns the stride-timing variability alone, without any fit.

### Comparing runway and ladder

```matlab
out = csp_run_phase_comparison();     % frozen reference table + phase-binned maps
out.counts, out.proportions           % group sizes and the chi-square of the phase-locked share
out.amplitude, out.circular           % locking-amplitude t-test, preferred-phase circular test
```

These statistics run on the manuscript's frozen firing-rate maps (`matrixes_FR_and_Null_iter1_onNOStepsSelection_DTW.mat`) and reference table, not on a fresh `csp_run_phase_dtw`, because the maps are not produced by the pipeline yet. The preferred-phase test is the circular common-median test (Fisher 1995); the manuscript script's comments call it Mardia-Watson-Wheeler, which it is not.

The neurons recorded in both tasks (same cluster of the same recording; 47 in the frozen data) are compared with themselves in `out.paired`: how many are phase locked in both, in one or in neither task, and the shift of the preferred phase from runway to ladder with the share above 60 degrees (`shift_threshold_deg`). This is the manuscript scripts' paired analysis, which was switched off in them.

`out.paired.flows` holds the runway-to-ladder transitions of phase and event locking (all pairs and optotagged pairs), the counts behind the Sankey diagrams (`csp_fig_paired_sankey`, four of them: phase and event, all and optotagged). Pairs are matched on (recording, cluster id): matching on the cluster id alone, as `Analysis_event_Lock2.m` did, pairs three neurons with a neuron of another recording and counts 50 pairs instead of 47.

`csp_run_phase_comparison` also draws the thirteen phase panels of the manuscript scripts (`'draw', false` to skip): `phase_z_heatmap` and `phase_groups_heatmap` (phase profiles of every neuron, sorted by peak and grouped by stride modulation / phase locking), `phase_modulation`, `phase_proportions`, `phase_amplitude`, `phase_venn` (area-proportional, drawn by `venn.m` kept unchanged in `source_code/figure_generation/private/`), `phase_polar`, and for the paired neurons `phase_paired_heatmaps` and `phase_paired_shift`. They are saved under `figures/group/`. Differences from the scripts: the red transition line is the peak of the frozen warping reference as a fraction of the cycle (two panels of the scripts halve the index of the resampled reference a second time); the polar histogram of peak phases counts each peak bin once (the script's `histcounts` edges shift it by one bin).

### What it does not answer

Phase-locked and fixed-latency cells are distinguishable only across cycles of *different* duration. When `cycle_duration_cv` is small a fixed-latency cell will look phase-locked, and nothing computed here separates them. `csp_run_phase_dtw` itself draws nothing; the phase panels come from `csp_run_phase_comparison`.

---
## 11. Which event, not just which delay

The lag scan tells you a neuron's preferred channel, but the four step channels are staggered copies of one another, so a neuron locked to a single event correlates with all four at shifted lags. `csp_run_event_kernel` settles which of them, if any, carries something the others do not.

```matlab
k = csp_run_event_kernel(D);                   % the fit
csp_show(k)                                    % partition, kernels, time traces
csp_demo_event_kernel('datasets', D)           % + half-width sensitivity + lag scan
```

<details> <summary>Generated event-kernel examples</summary>

![Event-kernel variance partition](assets/usage/m0023_s03_ladder/kernel_partition.png)

![Event-kernel shapes](assets/usage/m0023_s03_ladder/kernel_shapes.png)

![Event-kernel fitted traces](assets/usage/m0023_s03_ladder/kernel_traces.png)

</details>

All four channels predict the neuron in **one** model, each with its own kernel over a window of ±150 ms or narrower — the span is capped strictly below each recording's own measured step cycle, so a short-cycle recording is fitted at a narrower window rather than an aliased one (`results.kernel_span_ms` records what was used) — so the fixed gait order is accounted for among the predictors. The result is a variance partition per neuron:

| Field | Meaning |
|---|---|
| `ev_full` | held-out R², all channels — coupled to the cycle at all? |
| `ev_single` | one channel alone — the gross association, inflated by the shared rhythm |
| `unique_ev` | what only that channel explains |
| `shared_ev` | what the four explain jointly and none owns |

**Read `shared_ev`, not the label.** An argmax always returns a preferred channel; a neuron whose shared term dominates cannot be attributed to one event at this gait regularity, and that is a result rather than a failed fit.

### How the partition is computed, and why it doesn't inherit the lag scan's problem

Each channel isn't one predictor column, it's a whole block: one column per lag tap across the kernel's half-width, so the fit is `rate = c + Σ_channel Σ_tap kernel(tap) · event(t − tap)` — ordinary multiple regression, just built from FIR-lagged columns. Regularizing it takes two penalty terms, not a plain `ridge()`:

- **Within a channel**, neighbouring taps are near-duplicate columns, so the penalty targets curvature (a second-difference term) rather than magnitude. That keeps the kernel shape smooth instead of letting adjacent taps zigzag to unstable, arbitrarily large values, which is what a plain L2 penalty would tolerate under that kind of collinearity.
- **Across channels**, the four step channels are themselves correlated (fixed gait order) — a small ordinary ridge term sits on top of the smoothness term mainly to keep the combined penalty matrix invertible: the smoothness term alone leaves each channel's constant offset unpenalized, and those four offsets are collinear with each other and with the intercept.

`unique_ev` and `shared_ev` are not read off this one fit's coefficients. They come from refitting the same regression with a channel's whole tap-block removed (`ev_drop`) or kept alone (`ev_single`), each scored on held-out folds, at the λ chosen once from the full model so no submodel can look better just by being less regularized. `unique_ev(b) = ev_full − ev_drop(b)`.

The four channels being correlated is the same problem that makes the lag scan ambiguous in the first place — putting them in one model doesn't sidestep that, so two things do the actual work. First, ridge under collinear predictors fails differently than OLS: instead of assigning credit unstably to whichever channel edges out numerically (OLS's behaviour when `X'X` is near-singular), ridge spreads weight across correlated predictors. So where two channels are hard to tell apart, the fit's own tendency is to split their credit rather than falsely crediting one — which surfaces directly as low `unique_ev` and high `shared_ev` for both, the honest outcome rather than a failure. Second, cross-validation is what confirms an attribution isn't just in-fold noise: a channel that picked up weight from a chance correlation in the training fold won't generalize to the held-out fold, so `unique_ev` only stays large and positive when a channel's contribution actually reproduces out of sample. Channels that are truly inseparable in a given dataset stay inseparable under this test too — that's the case the partition is built to report as `shared_ev`, not paper over.

Two things to know before quoting a number. These R² values are fractions of *within-trial* neural variance and are **not** comparable with a lag-scan EV, which runs in the opposite direction. And the partition is conditional on the kernel half-width — `csp_demo_event_kernel` refits across half-widths so you can see what moves.

**Check phase locking alongside.** The kernel model assumes a fixed latency, so for a phase-locked neuron it is misspecified and its large shared term is the right answer for the wrong reason. See [§10](#10-phase-locking--where-in-the-cycle): `csp_run_phase_dtw` flags those neurons.

**Which channel a neuron actually encodes** — as opposed to which one it merely correlates with — needs the window centred on the response, not the event: pass `'window_mode', 'positioned'` and an onset PLS run's `results_root` as `'kernel_positioning_root'`. `csp_run_kernel_pls_agreement` then compares the most specifically encoded channel (largest significant unique variance) against the PLS-preferred channel automatically. See `paper_figures/README.md`'s "One run step" section for the exact call, and `docs/locomotor_encoding_methods.md` §7 for why the window can be repositioned but not widened past one step cycle.

To see all of it against known ground truth, on simulated data:

```matlab
csp_demo_synthetic_encoding()          % + a rigid control where nothing is knowable
```

`docs/locomotor_encoding_methods.md` explains the methods in full, with figures.

---

## 12. Compare the analyses

The PLS lag scan asks at what delay a neuron predicts each behaviour; the PSTH asks when it fires relative to each event onset. Same neurons, related questions.

```matlab
pls  = csp_run_pls(D,  'params', csp_params_pls('n_shuffle', 200),  'save', false);
psth = csp_run_psth(D, 'params', csp_params_psth('n_shuffle', 200), 'save', false);

[comparison, longTable] = csp_compare_psth_pls(pls, psth);
csp_fig_psth_pls_compare(comparison)
```

<details> <summary>Generated example — PSTH versus onset PLS</summary>

![PSTH versus onset PLS](assets/usage/m0023_s03_ladder/psth_pls_compare.png)

</details>

Neurons are matched by `cluster_id` and behaviours by name, so it survives either analysis having dropped a low-spike neuron. Both lag conventions are positive when the neuron *follows* the event, so a faithful neuron sits on the identity line of the left panel.

### Two settings decide whether this figure means anything

The call above uses the defaults and will warn twice. Both warnings matter.

**The PSTH latency is the argmax of |z| over the whole window.** A locomoting animal's PSTH oscillates for the entire window, so on a neuron with no real event locking that argmax lands on an arbitrary gait cycle. Pooling those pairs with the real ones produces scatter that looks like the two analyses disagree. Only pairs significant in both are interpretable, which needs a null on both sides — and the panel titles say which subset they correlated.

**Baseline normalization has almost no inferential power here.** The null circularly shifts event trains *inside* each segment, and because gait is rhythmic the shifted events stay locked to the rhythm: surrogate PSTHs are modulated nearly as strongly as the real one, so the baseline z rarely clears its own threshold. On `m0023_s01_runway`, **0 of 84** pairs reach significance. Scoring each bin against the surrogate mean and SD instead divides that shared rhythm out, which is what the legacy pipeline did:

```matlab
psth = csp_run_psth(D, 'save', false); % default window matches the PLS lag grid
c = csp_compare_psth_pls(pls, psth);
csp_fig_psth_pls_compare(c)
```

The two normalizations are different statistics and their z-scales are not interchangeable. Both are retained in the artifact. Figures and comparisons use the null statistic for inference; baseline remains available for fast, descriptive inspection.

### Cross-dataset summary tables

`csp_export_summary_tables()` joins stored PLS and PSTH artifacts without editing any source or cluster table. It writes a dataset-level TSV (one row per animal/session/condition), a neuron-behaviour TSV matching the inferential design, and a MAT artifact containing both tables.

---

## 13. Compare neurons across datasets

*Does a neuron give the same answer when the task changes?*

Two datasets from the **same recording** — the same animal on the runway and on the ladder — contain the same sorted clusters, so each neuron can be paired with itself.

### Simple

```matlab
p = csp_params_pls('n_shuffle', 200);
A = csp_run_pls('m0041_s02_runway', 'params', p, 'save', false);
B = csp_run_pls('m0041_s02_ladder',  'params', p, 'save', false);

[comparison, longTable] = csp_compare_datasets({A, B});
csp_fig_dataset_compare(comparison)
```

<details> <summary>Generated example — the same clusters across Runway and Ladder</summary>

![Cross-task neuron comparison](assets/usage/m0041_s02/cross_task_comparison.png)

</details>

Left panel: preferred lag in A against the same neuron's preferred lag in B, with the identity line. Right: the distribution of lag differences for the pairs significant in **both** runs. Filled markers are those pairs; open markers failed significance in at least one run and their lag is the argmax of a flat scan.

```matlab
comparison.datasets       % neurons and significant count per dataset
comparison.pairs          % per behaviour: lag correlation, median |dlag|
longTable                 % one row per (recording, cluster, behaviour)
```

### When nothing is significant

Max-statistic FWER over 16 neurons × 4 behaviours × 41 lags admits very few cells. If the comparison reports zero pairs, look at the uncorrected picture before concluding the neurons disagree:

```matlab
comparison = csp_compare_datasets({A, B}, 'correction', 'raw');
```

On `m0041_s02` this gives 11 neuron-behaviour pairs significant in both, a median lag difference of 0 ms, and a lag correlation of 0.43 for R swing — the filled points sit on the identity line. That is the convergence result; it is a *look*, not a reportable p.

### Matching rule

Pairing is by `cluster_id` and **only within one `recording_id`**. Cluster ids are assigned per sort, so cluster 53 in one animal has nothing to do with cluster 53 in another. Four recordings have both conditions under one session and are therefore pairable: `m0031_s02`, `m0040_s02`, `m0041_s02`, `m8518_s03`.

### Group

Across *different* animals no per-neuron pairing exists, and convergence is a population question — use the group figures, which pool every dataset in a condition:

```matlab
csp_demo_all('datasets', 'runway')       % writes condition/runway/fig05s3a_pls_population_ev etc.
```

---

## 14. Figures and the paper manifest

Every published panel is one row of `csp_paper_manifest`, naming the Results artifact it reads and the function that draws it. Nothing else decides what goes in a figure.

```matlab
M = csp_paper_manifest();
{M.figure_id}'

paths = csp_make_all_figures('datasets', D);              % everything drawable
paths = csp_make_all_figures('only', {'fig05d_pls_preferred_lag_map'});
```

Figures **never compute**: `csp_make_all_figures` loads stored Results and fails with a clear message if they are missing. Output goes to `<data_root>/results/figures/` and is disposable — anything a figure shows must be reconstructible from an artifact.

Saving one figure by hand:

```matlab
fig = csp_fig_lag_heatmap(results);
csp_save_figure(fig, 'pls_lag_heatmap', 'subdir', D);
```

If you run many figures in one batch script, `csp_make_all_figures` closes each after saving (`'close', false` to keep them).

**Not every row is dispatchable.** A handful of manifest rows — the ones that compare *across* runs, e.g. `fig06d_kinematic_onset_correlation` (kinematics vs. onset) or `fig05s2e_kernel_pls_preferred_agreement` (event-kernel vs. PLS) — carry a made-up `analysis` tag matching no real analysis name, so `csp_make_all_figures` always skips them. They are listed only for discoverability and are drawn through their own `csp_run_*` function instead. Query which rows these are:

```matlab
crossRun = M(ismember({M.analysis}, {'reference_table', 'global_model_table', 'pls_kernel_significance'}));
{crossRun.figure_id}'
```

`paper_figures/README.md` documents the full manifest schema, gives more query examples (filter by analysis, by scope, inspect a row's `table`/`columns`), and lists every figure and cross-run comparison script this project can produce.

---

## 15. Everything at once

The answer to *"run this analysis and show me the figures"*:

```matlab
csp_demo_all()                                       % the typical full run: onset + kinematics + event-kernel
csp_demo_all('datasets', D)                          % same, restricted to one dataset
csp_demo_all('datasets', D, 'legacy_psth', false)   % modern PSTH instead of the cleanup_v2-compatible default
csp_demo_all('datasets', D, 'analyses', 'psth')     % one onset analysis and its figures, nothing else
csp_demo_all('datasets', 'runway')                  % one condition, + group figures
csp_demo_all('n_shuffle', 200)                      % publication-grade
csp_demo_all('render', false)                       % compute only
```

Compute and drawing stay separated even here: it runs the analyses, which write Results artifacts, then calls `csp_make_all_figures`, which only reads them.

Group figures need every dataset in their condition, so a run restricted to one dataset draws the per-dataset panels and skips the group ones with a message.

**Time.** With `n_shuffle = 0` the whole sweep is a couple of minutes. The null dominates everything: PLS re-runs the full lag scan per shuffle, so 200 shuffles is roughly 200× the PLS cost. Run one dataset first to calibrate.

**Less than everything.** `csp_run_analysis_set('behaviour_set', 'onset', 'analyses', {'psth'})` runs one analysis into its own run folder, without touching the others — this is what every batch preset (`csp_run_onset_batch`, `csp_run_kinematics_batch`, `csp_demo_all`) calls underneath. `csp_run_kinematics_batch` also draws the cross-run comparison figures (kinematics vs. onset, the step-amplitude tracking test) by default, provided a prior onset run is on disk. `paper_figures/README.md` has the full walkthrough — full run, one step, and generating the cross-run figures standalone once both runs exist.

---

## 16. Reading the results honestly

**`all_lag_ev` can go negative.** Cross-validation holds out trial-contained blocks of one median detected step by default, not individual timepoints. The all-lag model still fits neurons × 41 lags and can overfit near-collinear predictors. Component tuning includes the intercept-only zero-component model. **Use the zero → optimal contrast.**

**The lag scan's four channels are competing regressors.** A neuron locked to one event will score on all four at shifted lags. The lag scan cannot tell you which; `csp_run_event_kernel` can, and says how much was never attributable. See [§11](#11-which-event-not-just-which-delay).

**Resultant length is not effect size.** It falls with spike count, so a neuron with 30 spikes can sit far out on the polar plot by chance. The Rayleigh p, not the radius, is what says whether to believe it.

**Ranking by peak |z| selects the sparsest neurons.** z is the response divided by the baseline SD, and a cell with thirty spikes has a tiny baseline SD. Every per-neuron tile prints its spike count so a tile can be discounted without opening the data.

Both of the first two stem from one choice: the analysis is parameterised in *fixed delay*.

---

## 17. Cheat sheet

| Command | What it does |
|---|---|
| `csp_recordings()` | the 9 recordings |
| `csp_list_datasets()` | the 13 units of analysis |
| `csp_load_dataset(id)` | build or load a Dataset |
| `csp_behaviour(id)` | list valid behaviour names |
| `csp_behaviour(id, spec)` | load behaviours by name |
| `csp_plot_steps(id)` | check step detection |
| `csp_plot_stick_diagram(id)` | hindlimb skeleton over time |
| `csp_plot_raster(id)` | spike raster |
| `csp_plot_boundary_diagnostic(id)` | what the boundary handling retains |
| `csp_run_psth(id)` | event-locked firing |
| `csp_run_pls(id)` | which behaviour, at what lag |
| `csp_run_phase_dtw(id)` | phase locking to the warped step cycle |
| `csp_compare_psth_pls(pls, psth)` | the two analyses, same neurons |
| `csp_compare_datasets({A, B})` | the same neurons, two tasks |
| `csp_run_event_kernel(id)` | which event, and how much is unattributable |
| `csp_run_kinematic_step_amplitude(...)` | does a neuron predict step-to-step amplitude, or only the average step shape? |
| `csp_run_kernel_pls_agreement(...)` | cross-run: event-kernel's channel vs. PLS-preferred channel |
| `csp_report_values(...)` | traceable table of every number a written report quotes |
| `csp_show(results)` | draw the manifest figures for a results struct |
| `csp_make_all_figures(...)` | draw from stored Results |
| `csp_demo_all(...)` | compute and draw, one call |

Every `csp_run_*` takes `'params'`, `'dataset_params'`, `'save'` and `'render'`, and nothing else. `'render'` delegates to `csp_show` and draws nothing itself, so the drawing code stays in the figure layer. Figure functions take `'visible'`; `csp_demo_all` and `csp_behaviour` take `'render'`; `csp_make_all_figures` and `csp_walkthrough` take `'close'`. Passing an unknown option prints the valid list.

### Joint-angle PLS batch

The June/July continuous-target preset is available in the restructured pipeline as `csp_run_kinematics_batch` (a thin preset over the shared engine `csp_run_analysis_set`). It runs all registered datasets by default with bilateral ankle, knee and hip angles. mouse-x position/speed/acceleration used to be three more targets alongside these; dropped -- back1_x (the "mouse-x" marker) is still read as raw data, just no longer a PLS target itself, since it's what the joint angles and X-coordinates are normalized against.

```matlab
report = csp_run_kinematics_batch();
```

<details> <summary>Generated example — joint-angle population model</summary>

![Joint-angle PLS](assets/usage/m0023_s03_ladder/kinematic_population_ev.png)

</details>

Every call is its own `csp_begin_run` session (`runs/<timestamp>_kinematics/`), never auto-pruned. `csp_augment_reference_table` reads the most recent `Ref_table_*.mat` across every run folder -- or `<data_root>/bridge/data/Ref_table_260909.mat` (the frozen sole reference; same `No_SS_Cluster_ID_Table` variable, same 21 columns as its retired predecessors `Ref_table_260901.mat` and `Ref_table_260817.mat`) if no run has written one yet -- adds `PLS1_kin_*`/`PLS2_kin_*` columns, and writes the updated copy into this run's own `tables/` folder. The frozen source and every other run's snapshot are never touched.

For a quick descriptive check without permutation inference or figures:

```matlab
report = csp_run_kinematics_batch( ...
    'datasets', 'm0023_s01_runway', 'n_shuffle', 0, 'render', false);
```

The target preset and zero/optimal/all-lag model classes match the historical July 3 batch at commit `9fa7069`. The estimator is the current restructured, step-block implementation rather than the historical joint multi-output coordinate-descent optimizer.
