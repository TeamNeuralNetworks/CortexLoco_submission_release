# Reproducible analysis batches

Run `csp_startup` from the project root before calling these functions.

README preview images are reproducible through the same manifest:

```matlab
csp_regenerate_readme_figures();
```

This uses `m0023_s03_ladder`, because mouse 0023 session 01 is Runway-only, and writes the three PNG previews under `docs/assets/readme/`.

The complete illustrated `docs/USAGE.md` walkthrough has its own resumable generator:

```matlab
csp_regenerate_usage_figures();
csp_regenerate_usage_figures('recompute', false); % redraw only
```

It writes 18 PNGs under `docs/assets/usage/`, covering raw data through the continuous-kinematic and cross-task models.

## Three ways to reproduce a figure

1. **[Full run](#full-run)** — `csp_demo_all()`, the one entry point. Computes every onset analysis, the kinematics batch, and the event-kernel model, for every registered dataset, then draws everything the manifest can dispatch.
2. **[One run step](#one-run-step)** — `csp_run_analysis_set(...)` (the shared engine underneath every batch preset and `csp_demo_all` itself) with an explicit `'analyses'` subset, or one `csp_run_*` call on one dataset with `'save', false` for the fastest possible check.
3. **[Cross-run comparison figures](#cross-run-comparison-figures)** — figures that read across two or more completed runs (onset + kinematics, or PLS + event-kernel) through the accumulating reference table, rather than one run's own Results artifacts. Several of these already run automatically as part of step 1 or 2; the rest are standalone scripts called once the runs they compare exist.

The [manifest](#using-the-manifest) is what step 1 and 2 dispatch through, and what step 3's "listed but not dispatchable" rows document without dispatching.

## Full run

```matlab
run('csp_startup')
report = csp_demo_all();
```

This reproduces the validated modern PSTH, PLS, DTW phase locking, event-kernel and PSTH-versus-PLS-comparison analyses, summary tables, and all the onset-scope figures for every registered animal and condition, against the 4 default step events, plus the continuous-kinematic PLS batch and its own cross-run figures (below). It uses 200 deterministic permutations by default and `legacy_psth = true` (the cleanup_v2-compatible PSTH) by default — see `csp_demo_all.m`'s own header for the complete option list; the ones you are most likely to reach for:

```matlab
csp_demo_all('n_shuffle', 2000)                    % publication-grade inference
csp_demo_all('legacy_psth', false)                 % modern PSTH instead of the cleanup_v2-compatible default
csp_demo_all('datasets', 'runway')                 % one condition only
csp_demo_all('render', false)                      % compute only, draw nothing
```

Both event-kernel models run by default: the onset model ("onset residuals") and the same model on the six joint angles ("kinematics residuals"). Both use positioned windows by default (`'kernel_window', 'positioned'`), placed from this same call's onset PLS and kinematics PLS respectively, and both share one window span per recording, capped by its step cycle.

Each behaviour_set/analysis group this call covers — the onset analyses together, kinematics, onset event-kernel, kinematics event-kernel — lands in its OWN timestamped `runs/<timestamp>_<label>/` folder (`csp_begin_run`, one per `csp_run_analysis_set`/`csp_run_kinematics_batch` call), never auto-pruned:

```text
<data_root>\results\runs\
  <timestamp>_onset\
    data\psth\, pls\, phase_dtw\, event_kernel\, psth_bouts\, psth_pls_compare\, summary\
    figures\...
    tables\summary\..., Ref_table_<timestamp>.mat, global_model_summary.tsv
  <timestamp>_kinematics\
    data\pls\
    figures\...
    tables\Ref_table_<timestamp>.mat, global_model_summary.tsv, kinematic_step_amplitude_*.tsv
  <timestamp>_onset_residuals\
    data\event_kernel\
    figures\...
    tables\Ref_table_<timestamp>.mat, kernel_pls_agreement_*.tsv
  <timestamp>_kinematics_residuals\
    data\event_kernel\
    figures\...
    tables\Ref_table_<timestamp>.mat
  group\
    fig_pls_onset_kinematics_agreement.pdf, ...   (standalone cross-run scripts save here)
```

`Ref_table_<timestamp>.mat` and `global_model_summary.tsv` are each a complete cumulative snapshot as of that run (read the latest one, across every run, to see the current combined state) — not a shared file every run appends to, so deleting a run folder never orphans a partial history elsewhere. See `csp_augment_reference_table.m` and `csp_export_global_model_table.m`. This is also what makes the cross-run figures below possible: a later run's snapshot inherits every earlier run's columns.

## One run step

Running less than everything never disturbs another run's folder, because every `csp_run_analysis_set` call opens its own `csp_begin_run` session. Three ways to run less, from coarsest to finest:

**One behaviour_set, a subset of analyses** — the shared engine underneath every batch preset:

```matlab
report = csp_run_analysis_set('behaviour_set', 'onset', 'analyses', {'psth'});          % PSTH only
report = csp_run_analysis_set('behaviour_set', 'onset', 'analyses', {'pls', 'phase_dtw'});   % two analyses, one run folder
report = csp_run_analysis_set('behaviour_set', 'kinematics', 'analyses', {'pls'});       % == csp_run_kinematics_batch's core call
```

**`csp_demo_all` with `'analyses'`** does the same for the onset behaviour set, and can add or drop kinematics/event-kernel (each of which always gets its own run folder regardless of what else is requested):

```matlab
csp_demo_all('analyses', 'psth')                 % onset PSTH only
csp_demo_all('analyses', {'psth', 'pls'})        % onset PSTH + PLS, nothing else
csp_demo_all('analyses', {'event_kernel'})       % event-kernel only
```

**One dataset, one function call, no run folder at all** — the fastest way to check a change:

```matlab
[psth, ~] = csp_run_psth('m0023_s01_runway', 'save', false);
csp_show(psth, 'only', 'fig03e_psth_peak_grid');

k = csp_run_event_kernel('m0023_s01_runway', 'save', false);
csp_show(k);
```

### The event-kernel model's two window modes

`csp_run_event_kernel` / `csp_run_analysis_set(..., 'analyses', {'event_kernel'})` take a `'kernel_window'` option:

- **`'fixed'`** (default) — every neuron's window is `params.kernel_range_ms` centred on the event, capped per recording — never widened — to stay strictly below that recording's own measured step cycle (`csp_event_kernel_span`; see `docs/locomotor_encoding_methods.md` §7 for why the cap only narrows).
- **`'positioned'`** — each neuron's window is instead placed on its own two highest-EV onset-PLS peaks (`csp_event_kernel_positions`), so the response the model needs to see is inside the window rather than merely alias-free. This needs an onset PLS run to already exist:

```matlab
onset  = csp_run_analysis_set('behaviour_set', 'onset', 'analyses', {'pls'});
kernel = csp_run_analysis_set('behaviour_set', 'onset', 'analyses', {'event_kernel'}, ...
    'kernel_window', 'positioned', 'kernel_positioning_root', onset.results_root);
```

The kinematics event-kernel model works the same way, positioned from a kinematics PLS run (never an onset one: `csp_run_event_kernel` refuses a positioning run whose channels differ from the kernel's), and writes `kinematics_residuals_positioned_*` columns:

```matlab
kin    = csp_run_kinematics_batch();
kkern  = csp_run_analysis_set('behaviour_set', 'kinematics', 'analyses', {'event_kernel'}, ...
    'kernel_window', 'positioned', 'kernel_positioning_root', kin.results_root, 'run_label', 'residuals', ...
    'min_spikes_source', 'legacy_ref_table');   % the kinematics batch's own default, so both see the same neurons
```

`csp_demo_all` makes both calls for you with every setting matched; prefer it.

Joint angles are z-scored before the fit so the six channels share one penalty scale; their kernels are therefore per SD of the angle. A kinematics kernel's peak lag is not a response latency: a slowly varying angle correlates with itself beyond the window, and about a third of kinematic kernel peaks sit on a window edge even when positioned. Read `unique_ev`, not `lag_ms`, for this model.

`kernel.reference_table` then carries `onset_residuals_positioned_*` columns alongside any earlier `onset_residuals_*` (fixed-window) columns — the two window modes never overwrite each other's columns, so both can be compared from the same reference-table snapshot. `csp_run_analysis_set` draws `fig05s2e_kernel_pls_preferred_agreement` automatically after either call, as soon as the reference table also carries an onset PLS run's columns — see below.

## Cross-run comparison figures

These figures read the reference table (`csp_augment_reference_table`'s output, `Ref_table_<timestamp>.mat`) or the global-model table (`csp_export_global_model_table`'s output, `global_model_summary.tsv`), not one run's own `data/<analysis>/<dataset_id>/` artifacts. Both tables accumulate columns from every run that has ever written to them, across run folders (`csp_augment_reference_table.m`'s own "VERSIONING" section), so a cross-run figure needs only that the runs it compares already exist somewhere under `runs/` — it does not care which call produced them or when.

### Generated automatically

| When | What runs | Figure(s) |
|---|---|---|
| after any `event_kernel` analysis, once the reference table also carries a PLS run over the same channels (onset kernel vs `PLS2_onset`, kinematics kernel vs `PLS2_kin`) | `csp_run_kernel_pls_agreement` | `fig05s2e_kernel_pls_preferred_agreement`, in that kernel run's `figures/group/` — most specifically encoded event-kernel channel vs. PLS-preferred channel, graded by side and swing/stance (onset) or side and joint (kinematics) |
| after `csp_run_kinematics_batch`'s `pls` step (`'onset_correlation'`, default true), once an onset PLS run exists | `csp_run_kinematic_onset_correlation` | `fig06d_kinematic_onset_correlation` — per-neuron kinematics vs. onset EV |
| after `csp_run_kinematics_batch`'s `pls` step (`'global_model_correlation'`, default true) | `csp_run_global_model_kinematic_onset` | `fig06s1a_global_kinematic_onset_model` — population-level kinematics vs. onset EV |
| after `csp_run_kinematics_batch`'s `pls` step (`'group_map'`/`'group_pie'`, default true) | `csp_run_kinematic_group_map`, `csp_run_kinematic_group_pie` | condition-pooled kinematic lag/EV map, and `fig06e_kinematic_channel_preference_summary` (Runway/Ladder) |
| after `csp_run_kinematics_batch`'s `pls` step (`'step_amplitude'`, default true) | `csp_run_kinematic_step_amplitude` | 5 figures + 3 tables testing whether a neuron predicts step-to-step amplitude or only the average step shape (see its own header) |

A plain `csp_demo_all()` — onset, then kinematics, then event-kernel — runs every one of these without any extra call, provided the onset run it just wrote is the one auto-discovered. To point a later kinematics-only sweep at an onset run from an earlier session instead of the default auto-discovery:

```matlab
report = csp_run_kinematics_batch('onset_results_root', '<that onset run''s results_root>');
```

### Standalone — run once both runs exist

| Script | Figure(s) | Needs |
|---|---|---|
| `csp_run_pls_onset_kinematics_agreement()` | `fig_pls_onset_kinematics_agreement` — onset-vs-kinematics PLS2 significance pie | onset + kinematics runs |
| `csp_run_pls_domain_only_examples('category', 'onset_only')` (or `'kinematics_only'`) | `fig_pls_<category>_page%02d` — real-vs-predicted traces for neurons significant in exactly one domain | onset + kinematics runs |
| `csp_run_pls_kernel_significance()`, and `('behaviour_set', 'kinematics')` | `fig05s2e_pls_kernel_significance_agreement` (and `..._kinematics`) — does "spiking predicts behaviour" (PLS) agree with "behaviour predicts spiking" (event-kernel `ev_full`)? | PLS + event-kernel runs of the same behaviour set |
| `csp_run_psth_pls_control_grid('condition', 'ladder')` | `fig_control_psth_pls_<condition>_page%02d` — exhaustive per-neuron PSTH+PLS overlay/raster diagnostic, one row per neuron | one onset run with both `psth` and `pls` |
| `csp_report_values()` | no figure — writes `report_values.tsv`, one traceable row (`tag`, `scope`, `value`, `n`, `units`, `source`) per number quoted in a written report | whichever runs the report cites; edit its `'*_run'` options to point at them |

All five read the newest `Ref_table_*.mat` across `runs/*/tables/` (or an explicit `'ref_table_path'`) unless noted otherwise, and error with a clear message naming the missing columns or results if a run they need is not yet on disk. None of the five is dispatched through `csp_make_all_figures` — see "Using the manifest" for why some manifest rows are listed but not dispatchable, and why these five are not in the manifest at all.

## Using the manifest

`csp_paper_manifest()` is the single source of truth for what each published figure reads and how it is drawn — its own header documents every field (`figure_id`, `analysis`, `scope`, `datasets`, `draw_fn`, `caption`, `table`, `columns`, `raw_fields`, `secondary_*`). Three things to know before querying it:

**Most rows are dispatchable.** `csp_make_all_figures` and `csp_show` walk the manifest and call `draw_fn(results, style)` on whichever `results` matches a row's `analysis`/`scope`/`datasets`. This is what "Full run" and "One run step" draw through above.

**A few rows are listed but not dispatchable.** `fig06d_kinematic_onset_correlation`, `fig05s2e_kernel_pls_preferred_agreement`, `fig06s1a_global_kinematic_onset_model` and `fig05s2e_pls_kernel_significance_agreement` carry a made-up `analysis` tag (`'reference_table'`, `'global_model_table'`, `'pls_kernel_significance'`) that matches no real analysis name, specifically so `csp_make_all_figures`'s dispatch loop always skips them. They are listed here for discoverability — what they read, what they show, one line of caption — but always drawn through their own `csp_run_*` function, because their data spans multiple runs rather than living in one dataset's Results artifact.

**Some figures are not in the manifest at all.** The five standalone scripts above, and the kinematic step-amplitude figures, predate — or fall outside — the schema-versioned manifest pipeline; each documents its own outputs in its own header instead.

Four worked examples:

```matlab
M = csp_paper_manifest();

% every figure id, in manifest order
{M.figure_id}'

% every PLS figure, per-dataset scope only
pls = M(strcmp({M.analysis}, 'pls') & strcmp({M.scope}, 'per_dataset'));
{pls.figure_id}'

% the rows that are listed but not dispatchable (see above): their "analysis"
% is a sentinel matching no real csp_run_* analysis name
crossRun = M(ismember({M.analysis}, {'reference_table', 'global_model_table', 'pls_kernel_significance'}));
for i = 1:numel(crossRun)
    fprintf('%-42s %s\n', crossRun(i).figure_id, crossRun(i).caption);
end
```

## Draw specific figures

If the analyses already ran and the Results artifacts exist, redraw only the figures you want from the manifest:

```matlab
run('csp_startup')

csp_make_all_figures('datasets', 'm0023_s01_runway', 'only', {
  'fig03e_psth_peak_grid' ...
  'fig03g_psth_lag_summary'});
```

What those ids draw:

- `fig03e_psth_peak_grid`: peak PSTH `|z|` per neuron x event, with the peak value and lag written in each cell
- `fig03g_psth_lag_summary`: the original connected per-cluster PSTH lag dots, filled when significant

From an in-memory result instead of saved artifacts:

```matlab
[psth, ~] = csp_run_psth('m0023_s01_runway', 'save', false);
csp_show(psth, 'only', {'fig03e_psth_peak_grid', 'fig03g_psth_lag_summary'});
```

## All analyses and figure families

High-level analysis families available from the restructured branch:

| Analysis | Main entry point | Outputs |
|---|---|---|
| Dataset build | `csp_build_dataset(...)` | canonical Dataset artifact |
| PSTH | `csp_run_psth(...)` | per-dataset PSTH Results + long table |
| PSTH quiet bouts | `csp_run_psth_bouts(...)` | quiet-bout diagnostic Results |
| PLS lag scan | `csp_run_pls(...)` | per-dataset PLS Results + long table |
| Phase locking | `csp_run_phase_dtw(...)` | per-dataset DTW phase-locking Results + long table (no figures) |
| PSTH vs PLS | `csp_run_psth_pls_compare(...)` | matched comparison Results + long table |
| Event kernel | `csp_run_event_kernel(...)` | per-dataset event-kernel Results + long table; window placement (`params.window_mode` `'fixed'`/`'positioned'`, or `csp_run_analysis_set`'s `'kernel_window'`) |
| Peak-lag panels | `csp_run_peak_lag_summary(...)` | lag lollipop, lag against reliability / delta FR, lag density, anticipation counts and dispersion tests from one reference table (`csp_peak_lag_summary` + `csp_fig_peak_lag_*`); TSVs under `tables/peak_lag/` |
| Phase comparisons | `csp_run_phase_comparison(...)` | stride modulation, stride / phase / event locked sets, chi-square of the phase-locked share, locking-amplitude and preferred-phase tests from the frozen reference table and phase-binned maps (`csp_phase_comparison`) and their thirteen panels (`csp_fig_phase_*`: z-scored and grouped phase heatmaps, stride modulation, phase-locked share, locking amplitude, Venn diagram, polar plots, paired-neuron heatmaps and preferred-phase shift; `csp_fig_paired_sankey`: runway-to-ladder fate of paired neurons, phase and event locking, all and optotagged); TSVs under `tables/phase_compare/` |
| Onset batch | `csp_run_onset_batch(...)` | one timestamped run folder: PSTH/PLS/DTW phase locking/event-kernel, figures, tables |
| Kinematics batch | `csp_run_kinematics_batch(...)` | one timestamped run folder: continuous-target PLS, figures, tables, and (by default) every cross-run figure that only needs this run plus an onset run |
| Kinematic step-amplitude | `csp_run_kinematic_step_amplitude(...)` | 5 figures + 3 tables: does a neuron predict step-to-step amplitude, or only the average step shape? |
| Kernel/PLS channel agreement | `csp_run_kernel_pls_agreement(...)` | cross-tabulation + confusion figure: event-kernel's most specifically encoded channel vs. PLS-preferred channel |
| Onset-kinematics PLS agreement | `csp_run_pls_onset_kinematics_agreement(...)` | significance-overlap pie, cross-run |
| PLS/event-kernel significance agreement | `csp_run_pls_kernel_significance(...)` | cross-run agreement figure |
| PSTH/PLS control grid | `csp_run_psth_pls_control_grid(...)` | exhaustive per-neuron overlay/raster diagnostic |
| Report-value verification | `csp_report_values(...)` | traceable `report_values.tsv`: one row per number a written report quotes, and the run/column it came from |

Complete figure catalog from `csp_paper_manifest.m`:

### Per-dataset PLS

| Figure id | What it draws |
|---|---|
| `fig05s3a_pls_population_ev` | zero-lag, optimal-lag, and all-lag population EV |
| `fig05a_pls_population_prediction_traces` | population-model predictions against observed behaviour |
| `fig05d_pls_neuron_lag_curves` | EV against lag, one line per neuron and behaviour |
| `fig05d_pls_preferred_lag_map` | preferred lag against peak EV |
| `fig05s1b_pls_neuron_lag_summary` | significant preferred lags within neuron, marker area scaled by EV |
| `fig05s1c_pls_neuron_lag_heatmap` | neuron x lag heatmaps, one panel per behaviour |
| `fig05e_pls_neuron_prediction_summary` | per-neuron peak EV distributions by behaviour |

### Per-dataset PSTH

| Figure id | What it draws |
|---|---|
| `fig03e_psth_peak_grid` | peak PSTH `|z|` per neuron x event, with value and lag text in each cell |
| `fig03g_psth_lag_summary` | connected per-cluster PSTH peak lags across events |
| `fig03g_psth_lag_heatmap` | event-locked PSTH heatmap, neurons sorted once |
| `fig03a_psth_neuron_traces` | one tile per neuron, all event channels overlaid |
| `fig03a_psth_neuron_raster` | raster plus PSTH for the strongest modulated neuron |

### Per-dataset PSTH bouts and cross-analysis

| Figure id | What it draws |
|---|---|
| `fig03h_psth_quiet_bout_anticipation` | quiet-bout excess firing and foot-position overlay |
| `fig05b_psth_pls_comparison` | per-dataset PSTH-vs-PLS lag/effect-size scatter |

### Per-dataset event-kernel model

| Figure id | What it draws |
|---|---|
| `fig05s2a_kernel_variance_partition` | unique versus shared explained variance by event channel |
| `fig05s2b_kernel_shapes` | fitted response kernels for the best-explained neurons |
| `fig05s2c_kernel_fitted_traces` | observed firing decomposed into channel contributions |
| `fig05s2d_kernel_neuron_summary` | significant channel-specific kernel terms by neuron |

### Group figures

These rows pool datasets by condition from the same manifest:

The Fig. 5E Runway and Ladder pies are generated from the complete two-condition sweep. Each tile reports its omnibus chi-square homogeneity p-value; white stars mark bins passing Holm-adjusted, two-sided Fisher exact tests.

| Figure id | What it draws |
|---|---|
| `fig05c_psth_pls_comparison_all` | pooled PSTH-vs-PLS scatter, all significance classes |
| `fig05c_psth_pls_comparison_both_significant` | pooled PSTH-vs-PLS scatter, both-methods-significant pairs only (circles only) |
| `fig05c_psth_pls_comparison_one_significant` | pooled PSTH-vs-PLS scatter, exactly-one-method-significant pairs only (PSTH-only or PLS-only triangles) |
| `fig05b_psth_pls_significance_agreement` | pooled agreement summary: both, PSTH only, PLS only, mismatch |
| `fig05s3a_pls_population_ev` | condition-level PLS population EV per dataset |
| `fig05d_pls_preferred_lag_map` | condition-level pooled preferred-lag versus EV map |
| `fig05s1b_pls_neuron_lag_summary` | condition-level neuron lag summary |
| `fig05e_pls_channel_preference_summary` | condition-level PLS preferred-channel summary |
| `fig05s2a_kernel_variance_partition`, `fig05s2d_kernel_neuron_summary` | condition-level event-kernel summaries |

The kinematics batch also writes `fig06e_kinematic_channel_preference_summary` for Runway and Ladder under `figures/condition/`. It is the three-panel kinematic counterpart of Fig. 5E; it omits the onset-only PSTH intersection panels, while retaining the same chi-square and white-star condition comparison.

### Cross-run figures (reference-table / global-model-table family)

Listed in the manifest for discoverability but never dispatched through `csp_make_all_figures` — see [Using the manifest](#using-the-manifest). Run each via the function named, either automatically (see [Cross-run comparison figures](#cross-run-comparison-figures)) or by hand.

| Figure id | What it draws | Run via |
|---|---|---|
| `fig06d_kinematic_onset_correlation` | per-neuron kinematics-vs-onset PLS2 EV | `csp_run_kinematic_onset_correlation()` |
| `fig05s2e_kernel_pls_preferred_agreement` | event-kernel most-specific channel vs. PLS-preferred channel, by condition | `csp_run_kernel_pls_agreement()` |
| `fig06s1a_global_kinematic_onset_model` | population-level kinematics-vs-onset PLS2 EV | `csp_run_global_model_kinematic_onset()` |
| `fig05s2e_pls_kernel_significance_agreement` | PLS significance vs. event-kernel `ev_full` significance | `csp_run_pls_kernel_significance()` |

### Not in the manifest (standalone scripts)

| Output | Run via |
|---|---|
| `fig_pls_onset_kinematics_agreement` | `csp_run_pls_onset_kinematics_agreement()` |
| `fig_pls_<onset_only\|kinematics_only>_page%02d` | `csp_run_pls_domain_only_examples('category', ...)` |
| `fig_control_psth_pls_<condition>_page%02d` | `csp_run_psth_pls_control_grid('condition', ...)` |
| `fig_kinematic_step_amplitude_group`, `fig_kinematic_step_examples_group`, `fig_kinematic_step_stats_group`/`_runway`/`_ladder` | `csp_run_kinematic_step_amplitude()` (auto inside `csp_run_kinematics_batch`) |
| `report_values.tsv` (no figure) | `csp_report_values()` |

## How to draw everything

Run every registered analysis and export the full figure manifest:

```matlab
report = csp_run_onset_batch();
```

Run a selected subset of analyses for one dataset, then draw only the figure ids you want:

```matlab
run('csp_startup')

csp_demo_all('datasets', 'm0023_s01_runway', ...
  'analyses', {'psth', 'psth_bouts', 'pls', 'phase_dtw', 'psth_pls_compare'});

% Event-kernel figures are a separate analysis family.
csp_run_event_kernel('m0023_s01_runway');

csp_make_all_figures('datasets', 'm0023_s01_runway', 'only', {
  'fig03e_psth_peak_grid' ...
  'fig03g_psth_lag_summary' ...
  'fig03g_psth_lag_heatmap' ...
  'fig03a_psth_neuron_traces' ...
  'fig03a_psth_neuron_raster' ...
  'fig05b_psth_pls_comparison' ...
  'fig03h_psth_quiet_bout_anticipation' ...
  'fig05s2a_kernel_variance_partition' ...
  'fig05s2b_kernel_shapes' ...
  'fig05s2c_kernel_fitted_traces'});
```

`csp_demo_all(...)` covers PSTH, PSTH bouts, PLS, DTW phase locking, and PSTH-vs-PLS. The event-kernel model is separate and is run with `csp_run_event_kernel(...)` or `csp_demo_event_kernel(...)`.

Draw from an in-memory result when you do not want to save artifacts first:

```matlab
[psth, ~] = csp_run_psth('m0023_s01_runway', 'save', false);
csp_show(psth, 'only', {'fig03e_psth_peak_grid', 'fig03g_psth_lag_summary', 'fig03g_psth_lag_heatmap'});
```
