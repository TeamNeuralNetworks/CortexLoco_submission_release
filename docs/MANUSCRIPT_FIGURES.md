# Manuscript figures: where each panel comes from

Inventory of every panel of `FiguresCortexLoco_261209.pdf` (Figs. 1-6, Extended Data Figs. 1-6) against the code that produces it. Built on 2026-12-16 from the panel contents and legends, and from the file names, headers and titles of the scripts. **Scripts were not run for this table**: a mapping marked "check" is a likely match, not a verified one.

Status codes

| Code | Meaning |
|---|---|
| **P** | in the pipeline: a `csp_fig_*` function exists and is drawn by a `csp_run_*` runner |
| **E** | only in `analysis_exploratory/`: to be integrated (clean function + runner + test) |
| **C** | only in `legacy_code/`: to be ported |
| **M** | no code found: to be written |
| **S** | schematic or photograph, drawn by hand, no code |

## Figure 1: framework

| Panel | Content | Source | Status |
|---|---|---|---|
| a, b, d, e | principle, setup, phase vs event schematics | | S |
| c | probe positions (mm), average waveforms, depth distribution of units | `manuscript_figures/csp_fig1c_edfig1b_waveforms.m` (WF and Coordinates columns of the frozen table; the injection-site contours of the original script are not drawn) | M2 (partly) |
| f | distribution of the deviation of step duration and stride length from the session median, per animal | `csp_step_cycle_variability` returns the cycle durations; no stride-length deviation, no figure | M |

## Figure 2: phase locking

| Panel | Content | Source | Status |
|---|---|---|---|
| a | example neuron: stride phases, foot height with spikes, step raster on the warped stride, normalised heatmap, MI, circular spike phases with MRV and one surrogate | `csp_run_phase_dtw` results hold the per-neuron statistics; `csp_run_phase_example(dataset, cluster)` draws the warped raster, rate by phase and polar vectors (foot-height trace, heatmap and MI not drawn) | P (partly) |
| b left | share of phase-locked neurons, runway and ladder (pies) | numbers: `csp_phase_comparison` `.counts`; `csp_fig_phase_proportions` draws bars, not pies | P (change style) |
| b right | fate of the neurons recorded in both tasks (Sankey) | corrected Sankey: `csp_fig_paired_sankey` (`sankey_phase_all`), flows in `out.paired.flows` (5 / 5 / 3 / 34, n = 47); the old n = 50 was an artefact of `Analysis_event_Lock2.m`, see "What this shows" | P |
| c | locking amplitude, runway vs ladder | `csp_fig_phase_amplitude` | P |

## Figure 3: event locking

| Panel | Content | Source | Status |
|---|---|---|---|
| a | two example event-locked neurons (raster on foot height, PSTH, first-step trace) | `csp_fig_neuron_raster`, `csp_fig_neuron_psth`; no first-step panel | P (partly) |
| b left | share of event-locked neurons, with the test between tasks | count from the reference table; the chi-square (`csp_proportion_test`) is not applied to event-locked yet | M (small) |
| b right | fate of the neurons recorded in both tasks (Sankey) | corrected Sankey: `csp_fig_paired_sankey` (`sankey_event_all`), flows 9 / 3 / 8 / 27 (the old 9 / 5 / 9 / 27 was the cluster-id artefact) | P |
| c | Venn of stride-modulated / event-locked / phase-locked | `csp_fig_phase_venn` (counts match: 39, 5, 21, 12, 8, 1) | P |
| d | number of gait events each event-locked neuron is aligned to | `csp_peak_lag_summary` `.neurons.sig` holds it; no figure | M (small) |
| e | best-aligned event (pies) with test | `csp_fig_group_pie` (check it is the best-alignment pie) | P (check) |
| f | reliability of event locking by best event | `csp_run_reliability`; **figure to update** (your note) | P (update) |
| g | \|mean delta FR\| against lag | `csp_fig_peak_lag_vs_value` ('events' mode); insets to check | P (check) |
| h, i | reliability and delta FR, first vs regular steps | `manuscript_figures/csp_fig3hi4c_reliability.m` (from `reliability_analysis_updated.m`, cleanup_v2; reads the pipeline table written by `paper_figures/csp_run_reliability_table`, not the frozen table; 16 figures + statistics table, run `all`) | M2 |

## Figure 4: corticospinal neurons

| Panel | Content | Source | Status |
|---|---|---|---|
| a | retrograde strategy (schematic); raster and PSTH of an optotagged neuron; waveform features of all units | raster and PSTH: `paper_figures/csp_run_opto_example(recording_id, cluster_id)` (unit chosen by the caller; port of the panel code of `Analysis_optotagging.m`); tagging: `csp_run_optotagging`; waveform features: need the raw recordings, see ED1b | P (partly) |
| b | phase- and event-locked share among CSn, with test; fate of the 5 tagged neurons in both tasks | phase part: `csp_phase_comparison` `.proportions` (optotagged); event-locked share among CSn still missing; Sankeys: `sankey_phase_optotagged`, `sankey_event_optotagged` | P + M |
| c top | peak lag against \|delta FR\| for CSn | `csp_run_peak_lag_summary('optotagged_only', true)` | P |
| c bottom | reliability first vs regular steps, CSn | same script, run `opto` (29 optotagged neurons) | M2 |

## Figure 5: PLS-onset and event-kernel models

| Panel | Content | Source | Status |
|---|---|---|---|
| a | models (schematic) | | S |
| b | example neuron, observed and predicted events | `csp_fig_pls_traces` (check) | P (check) |
| c | lag effect of the example neuron | `csp_fig_lag_curves` | P |
| d | OnDM vs PSTH agreement donuts, and correlation bars (EV vs \|z\|, lags) | `csp_fig_psth_pls_agreement`; bars: `csp_run_psth_pls_correlation_bar` → `csp_psth_pls_correlations` + `csp_fig_psth_pls_correlation_bar` (recomputed; four correlations in the TSV, all quoted in the text: EV vs z all pairs 0.817/0.849 n=208/236, both-significant 0.811/0.903 n=56/77; lag vs lag both-significant 0.734/0.556 n=56/77, plus all pairs; the figure draws the two EV vs z series; replaces the hard-coded script10) | P |
| e | example neuron, event-kernel fit | `csp_fig_kernel_traces` | P |
| f | leave-one-event-out R² | `csp_fig_kernel_partition` (check) | P (check) |
| g | event with the largest unique contribution (pies): 6 categories = 4 events + ambiguous + not significant (excluded neurons count as not significant), full population | `manuscript_figures/csp_fig5g_event_kernel_predictor_event.m` (runway 8/11/6/3 + 1 ambiguous + 80 not significant = 109; ladder 15/22/2/2 + 1 + 57 = 99) | M2 |
| h | unique R² against peak tap | `manuscript_figures/csp_fig5h_event_kernel_unique_r2_vs_lag.m` (from script11, never `script10_...`; 28/91 runway, 41/79 ladder; a pipeline re-implementation was identical and was removed) | M2 |

## Figure 6: kinematics

| Panel | Content | Source | Status |
|---|---|---|---|
| a | example joint angles over strides | `manuscript_figures/csp_fig6a_kinematic_rhythmic_example_trace.m` (m0022_s01_runway, 8 steps, 399 ms/step) | M2 |
| b | OnDM vs KinDM predictor donuts | `manuscript_figures/csp_fig6b_onset_vs_kinematics_overlap.m` | M2 |
| c | onset vs kinematics EV, double-significant neurons, Spearman | `manuscript_figures/csp_fig6c_onset_vs_kinematics_ev.m` | M2 |
| d | two example neurons: observed vs predicted angle, amplitude scatter | `manuscript_figures/csp_fig6d_amplitude_tracking_examples.m` | M2 |
| e | step-amplitude tracking per [neuron x angle] pair, and proportion of tracking neurons | `manuscript_figures/csp_fig6e_amplitude_tracking.m` (tracking by onset status); `csp_fig_kinematic_step_amplitude`, `csp_fig_kinematic_step_stats` | M2 + P |
| f | held-out EV against lag by joint, track+ / track- | `manuscript_figures/csp_fig6f_kinematic_ev_vs_lag.m` | M2 |
| g | encoding categories, non-optotagged vs CSn (stacked bars, brackets) | `manuscript_figures/csp_fig6g_encoding_categories.m`, then `csp_fig6g_stacked_bar.m` | M2 |

## Extended Data

| Fig. | Panel | Content | Source | Status |
|---|---|---|---|---|
| 1 | a | auto- and cross-correlograms | `csp_run_correlograms` (figure to check) | P (check) |
| 1 | b | waveform features, n = 161 | `manuscript_figures/csp_fig1c_edfig1b_waveforms.m` (WF column of the frozen table: 140 of the 161 units have a waveform, none for mouse 0040 and mouse 8518) | M2 (partly) |
| 1 | c | three example neurons (stride modulated, not) | `csp_run_phase_example(dataset, cluster)` (warped raster, rate by phase, polar), once per neuron; the neuron is an argument | P (partly) |
| 1 | d | normalised firing rate of all neurons, grey for non-modulated, MRV phase dots | `csp_fig_phase_groups_heatmap` (colormap and dots to adapt) | P (adapt) |
| 2 | a-d | step normalisation, DTW, surrogate test (schematics) | | S |
| 2 | e | paired neurons, heatmaps and phase shift | `csp_fig_phase_paired_heatmaps`, `csp_fig_phase_paired_shift` | P |
| 3 | a | PSTH on the four events and shuffle distribution | `csp_fig_neuron_psth`; the max\|z\| shuffle histogram is not drawn | M (small) |
| 3 | b | kinematics in the event-locking windows | `manuscript_figures/csp_edfig3bc_kinematic_correlation.m` (from `Kinematics_vs_ephys_Elock.m`, cleanup_v2; r per neuron, position and velocity: runway 33 valid, ladder 52) | M2 |
| 3 | c | firing vs position and velocity correlation in the window | same script (position r against velocity r) | M2 |
| 3 | d | event-locked neurons against probe position (AP, ML), per mouse | none | M |
| 3 | e | neuron both phase- and event-locked | `csp_run_phase_example(dataset, cluster)` for the phase view; the event-locked view is `csp_fig_neuron_psth`; the neuron is an argument | P (partly) |
| 4 | a, b | event cross-correlation, co-occurrence of alignments | `legacy_code/analysis/event_locking/Heatmap_correl_events.m` | C |
| 5 | a, b | OnDM vs PSTH EV and lag scatters | `csp_fig_psth_pls_group` / `csp_fig_psth_pls_compare` | P |
| 5 | c | OnEM vs OnDM donuts | `manuscript_figures/csp_edfig5c_onset_vs_event_kernel_overlap.m` (pies; donuts redrawn in Affinity from the counts). Counts [onset only, both, kernel only, neither]: runway 10/26/3/70, ladder 12/37/5/45 (a pipeline re-implementation gave identical counts and was removed as a duplicate) | M2 |
| 6 | a | number of angles per kinematic predictor neuron | `manuscript_figures/csp_edfig6a_n_angles_per_neuron.m` | M2 |
| 6 | b | joint distribution of track+ / track- pairs | `manuscript_figures/csp_edfig6b_joints_by_tracking.m` | M2 |
| 6 | c | population EV, zero lag vs all lags | `manuscript_figures/csp_edfig6_population_ev_table.m`, then `csp_edfig6c_population_ev_{onset,kinematics,lag_stats}.m` | M2 |
| 6 | d | population EV onset vs kinematics | `manuscript_figures/csp_edfig6d_population_ev_onset_vs_kinematics.m` | M2 |
| 6 | e | population EV vs number of predictor neurons (table) | `manuscript_figures/csp_edfig6e_population_ev_vs_n_predictors.m` | M2 |

## What this shows

- **Fig. 1f (step-duration variability):** `paper_figures/csp_run_step_duration_variability.m` (port of `Step_variability.m`, cleanup_v2; step duration only, the panels the script plots). Durations come from the legacy full-step traces of each Dataset; the script's original workspace variables (`All_full_step_*`) are not needed. Recordings with fewer than 4 steps are left out of the pool, as in the script.
  **Correction (found 2026-12-17, confirmed by the authors):** `Step_variability.m` divides the number of samples of each step by `FPS = 100`, but the step traces are sampled at 200 Hz (the 100 Hz is the video frame rate). Its step durations, and the stride-duration MADs of the manuscript (0.11 s runway, 0.19 s ladder), are therefore twice the real ones. The pipeline version uses the real sampling interval and gives MAD = 0.055 s (runway) and 0.093 s (ladder). The same factor 2 is in `FRalignStepsDTW.m` (`refDuration = length(refStep2)/100`, Hz axis of its example plot); `csp_phase_example_neuron` computes the rate from the time actually spent in each phase bin and is not affected. All other time axes of the pipeline use 200 Hz. The stride-size MADs (9.76 mm, 4.19 mm) are lengths, so not affected by this factor, but not yet reproduced.
- **Panels with no code at all (M):** 2a; 3h, 3i and 4c bottom (first steps); 3d; 4a (optotagging figure code is only in `check_optotagging.m`); ED1b, c; ED3a (shuffle histogram), b, c, d, e. Roughly a third of these are small additions to numbers the pipeline already returns (3b test, 3d, the first-step panels).
- **Panels to port from scripts (E, C):** the 14 exploratory scripts of Figs. 5g,h and 6, and ED5c-ED6e, plus ED4 from `legacy_code`. The Sankey diagrams (Figs. 2b, 3b, 4b) are now in the pipeline (`csp_fig_paired_sankey`, corrected pairing); the script's five-category Sankey by dominant event, not used in the manuscript, was not ported.
- **To update:** the reliability figures (3f, 3h, 3i, 4c bottom), as noted.
- **Error in the paired Sankeys (Figs. 2b and 3b), found 2026-12-16.** `Analysis_event_Lock2.m` pairs neurons with `intersect` on `Cluster_ID` alone, over the four shared recordings pooled (lines 385, 432-435, 485-488). Cluster ids are only unique within a recording: ids 7 (recordings 18 and 23), 54 (16 and 18) and 66 (16 and 18) each occur twice, so three neurons are paired with a neuron of another recording and counted twice. Reproduced from the frozen table: the script gives phase flows 5 / 7 / 5 / 33 and event flows 9 / 5 / 9 / 27 (n = 50), exactly the figure. Pairing on (recording, cluster id) gives 47 neurons, phase flows 5 / 5 / 3 / 34 (locked in both / runway only / ladder only / neither) and event flows 9 / 3 / 8 / 27. The Fig. 2b legend ("n = 50 neurons from 4 mice") and the Sankey numbers of Figs. 2b and 3b need correcting. The CSn Sankey (Fig. 4b, n = 5) is not affected (no duplicate ids among tagged neurons). The same `intersect` pattern is likely in the lag-shift section of the same script (line 558 onward): to check.
- **Numbers that already agree with the figures:** 19 % / 30 % phase locked, Venn counts of Fig. 3c, amplitude test of Fig. 2c, n = 109 / 99 of ED1d, 5 phase-locked paired neurons of ED2e.
