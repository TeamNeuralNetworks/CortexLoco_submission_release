# CortexLoco: locomotor analysis

Optotagged corticospinal neurons (layer 5), recorded alongside untagged layer-5 neurons from the same sessions, analysed against motion-capture behaviour during locomotion. Spikes come from sorted electrophysiology (Kilosort `phy_export`); behaviour from MOCAP marker coordinates: four gait-cycle events (R/L swing, R/L stance) plus continuous joint-angle and whole-body-translation kinematics. 7 animals, 2 conditions (Runway, Ladder), 13 recordings.

Scope is the locomotor PSTH / PLS / phase analysis. Anything the older codebase carried outside that scope lives on other branches.

## What this answers

During locomotion the four gait events occur in a near-fixed order, so a neuron whose activity is locked to one event is also correlated with all four, each at a different lag; a correlation-based analysis alone cannot distinguish a neuron that encodes one event from one that merely appears to encode all four. A related ambiguity: a neuron locked to a fixed **phase** of the step cycle has no fixed latency at all, but on average resembles a fixed-latency neuron closely. No single lag-based analysis can separate these cases; the four analyses below are used together, in the following order:

| Analysis | Question it answers | Example |
|---|---|---|
| PSTH (`csp_run_psth`) | Does this neuron fire at a consistent moment relative to an event, above a shuffled-event null? | `[psth, ~] = csp_run_psth('m0023_s01_runway');` |
| PLS lag scan (`csp_run_pls`) | Which behaviour channel — event or continuous kinematic — predicts this neuron best, and at what lead/lag? Answers *whether* something is predictable, not *which* event owns it (§4 of the methods doc explains why). | `[pls, ~] = csp_run_pls('m0023_s01_runway');` |
| Phase locking (`csp_run_phase_dtw`) | Is the neuron's firing tied to one point of the DTW-warped step cycle, whatever the stride speed? | `[phase, ~] = csp_run_phase_dtw('m0023_s01_runway');` |
| Event-kernel model (`csp_run_event_kernel`) | Of the four correlated onset channels, how much of a time-locked neuron's response is uniquely attributable to one, versus shared/ambiguous across several? | `k = csp_run_event_kernel('m0023_s01_runway');` |

The full reasoning, the synthetic-data demonstrations of this ambiguity, and where each analysis fails are in [locomotor_encoding_methods.md](locomotor_encoding_methods.md).

## Primary entry points

The commands most commonly called directly:

| Function | What it does | Example |
|---|---|---|
| `run('csp_startup')` | add the project paths once per MATLAB session | `run('csp_startup')` |
| `csp_demo_all(...)` | the one entry point: call bare for the typical full run (onset + kinematics + event-kernel), or override anything | `report = csp_demo_all();` |
| `csp_run_psth(...)` | one dataset, event-locked PSTH; explicit `psth_mode` or `legacy_psth` | `[psth, ~] = csp_run_psth('m0023_s01_runway');` |
| `csp_run_pls(...)` | one dataset, lag-scan PLS | `[pls, ~] = csp_run_pls('m0023_s01_runway');` |
| `csp_run_phase_dtw(...)` | one dataset, DTW phase locking | `[phase, ~] = csp_run_phase_dtw('m0023_s01_runway');` |
| `csp_run_event_kernel(...)` | one dataset, event-kernel unique-vs-shared event attribution | `k = csp_run_event_kernel('m0023_s01_runway');` |
| `csp_run_analysis_set(...)` | the shared engine behind every batch preset -- one behaviour_set, any subset of analyses, one run folder | `report = csp_run_analysis_set('behaviour_set', 'onset', 'analyses', {'psth'});` |
| `csp_make_all_figures(...)` | redraw figures from saved artifacts only | `csp_make_all_figures('datasets', 'm0023_s01_runway');` |
| `csp_show(...)` | draw selected figures from an in-memory result | `csp_show(psth, 'only', 'fig03e_psth_peak_grid');` |

Reproducing a run — a full run, one analysis step, or the cross-run comparison figures (onset vs. kinematics, PLS vs. event-kernel) — is documented in [paper_figures/README.md](../paper_figures/README.md), which also explains how to query `csp_paper_manifest()` directly.

## Available analyses and figures

Each analysis computes a result and saves it as an artifact; figures are drawn from that saved artifact separately, never inside the analysis itself (see [ARCHITECTURE.md](ARCHITECTURE.md)'s compute/figure boundary). The two tables below list what each side currently provides.

Analyses:

| | |
|---|---|
| `Dataset` | unified behaviour + spike artifact built by `csp_build_dataset(...)` |
| `PSTH` | event-locked firing-rate analysis via `csp_run_psth(...)` |
| `PSTH quiet bouts` | anticipatory firing around first steps after long quiet periods via `csp_run_psth_bouts(...)` |
| `PLS lag scan` | behaviour-prediction lag analysis via `csp_run_pls(...)` |
| `Phase` | DTW phase locking via `csp_run_phase_dtw(...)` |
| `PSTH vs PLS comparison` | matched neuron-behaviour comparison via `csp_run_psth_pls_compare(...)` |
| `Event-kernel model` | unique-vs-shared event attribution via `csp_run_event_kernel(...)` |
| `Summary tables` | batch exports via `csp_export_summary_tables(...)` |

Figures, drawn through the manifest:

| | |
|---|---|
| `PLS` | per-dataset population EV, lag curves, population map, neuron roster, lag heatmap, prediction summary |
| `PSTH` | peak `|z|` grid, connected peak-lag structure, event heatmap, per-neuron PSTH tiles, neuron raster/PSTH |
| `PSTH bouts` | quiet-bout anticipation panel |
| `PSTH vs PLS` | per-dataset compare scatter, two pooled condition splits, pooled agreement summary |
| `Event kernel` | variance partition, fitted kernel shapes, decomposed time traces |
| `Group figures` | condition-pooled PLS and event-kernel figures from the same manifest |

The authoritative list of figure ids is `paper_figures/csp_paper_manifest.m`; the human-readable catalog is in the paper-figure README (linked below).

## Example outputs

Single-recording examples use mouse 0023's Ladder recording. The registry has no `m0023_s01_ladder`: session 01 is Runway-only, so the corresponding example is `m0023_s03_ladder`.

### Event-locked population activity

Neurons are sorted independently by their strongest PSTH latency for display; the same four onset channels are used by the onset PLS model.

![PSTH heatmap for m0023_s03_ladder](assets/readme/m0023_s03_ladder/fig03g_psth_lag_heatmap.png)

### Population onset models

Held-out explained variance for zero-lag, globally selected optimal-lag, and all-lag population models.

![Population onset-model explained variance for m0023_s03_ladder](assets/readme/m0023_s03_ladder/fig05s3a_pls_population_ev.png)

### PSTH versus onset PLS

The comparison pairs each neuron/event channel across the two analyses and shows both latency agreement and effect-size agreement.

![PSTH versus onset PLS for m0023_s03_ladder](assets/readme/m0023_s03_ladder/fig05b_psth_pls_comparison.png)

These three PNGs are regenerated from MATLAB with:

```matlab
run('csp_startup')
csp_regenerate_readme_figures();                 % 20-shuffle documentation run
% csp_regenerate_readme_figures('n_shuffle', 200); % publication inference
```

The script recomputes the required PSTH, onset PLS, and comparison artifacts, then redraws only the three README panels through the paper manifest. `'recompute', false` redraws from matching stored artifacts without fitting.

Scripts in `paper_figures/`:

| | |
|---|---|
| `csp_demo_all.m` | the one entry point -- bare call for the typical full run, or override anything (absorbed the old csp_analysis_switchboard) |
| `csp_demo_event_kernel.m` | event-kernel demo, plus its kernel-width sensitivity check |
| `csp_demo_synthetic_encoding.m` | synthetic encoding demo |
| `csp_make_all_figures.m` | redraw figure manifest |
| `csp_paper_manifest.m` | figure manifest definition |
| `csp_run_kinematics_batch.m` | continuous-kinematic PLS batch (thin preset over csp_run_analysis_set); also runs the step-amplitude, group-map/pie and cross-run correlation figures by default |
| `csp_run_onset_batch.m` | onset-behaviour publication batch (thin preset over csp_run_analysis_set) |
| `csp_run_analysis_set.m` | shared engine every batch and csp_demo_all call; one csp_begin_run session per call |
| `csp_run_kinematic_step_amplitude.m` | does a neuron predict step-to-step kinematic amplitude, or only the average step shape? |
| `csp_run_kinematic_onset_correlation.m` | cross-run: individual-neuron PLS2 EV, kinematics vs onset |
| `csp_run_global_model_kinematic_onset.m` | cross-run: population PLS2 EV (zero/optimal/all-lag), kinematics vs onset |
| `csp_run_kernel_pls_agreement.m` | cross-run: event-kernel's most specifically encoded channel vs. PLS-preferred channel |
| `csp_run_pls_onset_kinematics_agreement.m` | cross-run: onset-vs-kinematics PLS2 significance pie |
| `csp_run_pls_kernel_significance.m` | cross-run: PLS significance vs. event-kernel `ev_full` significance |
| `csp_run_psth_pls_control_grid.m` | exhaustive per-neuron PSTH+PLS overlay/raster diagnostic |
| `csp_report_values.m` | traceable `report_values.tsv`: one row per number a written report quotes |
| `csp_show.m` | draw selected figures from one result |

The complete figure catalog, with manifest ids and redraw commands, is in [../paper_figures/README.md](../paper_figures/README.md).

## Further documentation

| | |
|---|---|
| [**USAGE.md**](USAGE.md) | Every feature with runnable examples: loading, plotting, the three analyses, statistics, group workflows, cross-dataset comparison. Start here for day-to-day use. |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How the code is organised and why: layers, identifiers, the artifact contract, known limits. |
| [DATA.md](DATA.md) | What lives on disk: the publication package, what is authoritative, manifests, scope. |
| [locomotor_encoding_methods.md](locomotor_encoding_methods.md) | What the encoding analyses compute, what they can conclude, and where they fail. |

---

## First-time setup

1. **External dependencies** — two MATLAB repos, kept outside git in `external/`:

   ```powershell
   git clone https://github.com/cortex-lab/spikes   .\external\spikes
   git clone https://github.com/kwikteam/npy-matlab .\external\npy-matlab
   ```

2. **Data location** — set `data_root` in [`../config/csp_paths.ini`](../config/csp_paths.ini). Raw inputs and manifests live under `source/` and `manifests/`; every generated dataset, analysis, figure, and table lives under `results/`.

3. **Path setup**, once per MATLAB session from the project root:

   ```matlab
   run('csp_startup')
   ```

   `csp_startup` adds only what the pipeline needs rather than `genpath`-ing the tree, and every function carries the `csp_` prefix, so nothing here collides with a toolbox or with other code already on the path.

4. **Check it works:**

   ```matlab
   csp_test_registry()             % 16 checks on the identifier scheme
   csp_test_layer_invariants()     % the compute/figure boundary
   csp_test_segment_boundaries()   % segment / PSTH / PLS edge isolation
   ```

---

## Minimal example

```matlab
run('csp_startup')

csp_list_datasets()                          % the 13 units of analysis
D = 'm0023_s01_runway';

csp_plot_steps(D)                            % is step detection sane?
csp_demo_all('datasets', D)                  % modern PSTH by default
csp_demo_all('datasets', D, 'legacy_psth', true)   % cleanup_v2-compatible PSTH
```

Figure calls after one dataset run:

```matlab
[psth, ~] = csp_run_psth(D, 'save', false);
csp_show(psth, 'only', 'fig03e_psth_peak_grid')     % peak |z| grid with lag text
csp_show(psth, 'only', 'fig03g_psth_lag_summary')   % original-style connected lag dots

```

See [USAGE.md](USAGE.md) for the complete set of examples.

---

## Identifiers

```
recording_id = m<mouse>_s<session>          m0023_s01
dataset_id   = <recording_id>_<condition>   m0023_s01_runway
```

Recordings are addressed only this way; there is no "animal 5" identifier. The full explanation is in the [Identifiers](ARCHITECTURE.md#identifiers) section of ARCHITECTURE.md.
