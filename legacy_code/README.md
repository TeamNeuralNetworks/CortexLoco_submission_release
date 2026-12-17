# Original analysis scripts: phase locking, reliability, delta firing rate

This folder holds the scripts of the original analyses that the pipeline in the rest of the repository builds on or cross-checks. They are kept as they were run for the manuscript, apart from the removal of personal paths and names: the folder layout is the original one and the analysis code has not been edited. They are not part of the validated pipeline and are not covered by the tests, except for the helper functions used by `tests/csp_test_phase_comparison.m`.

Authors of these scripts: Charlotte Bichara.

| Entry script | Role |
|---|---|
| `analysis/kinematic_ephys/Analysis_kinematic_vs_ephys_v5_eventLockPSTH3_PSTHobs.m` | computes DTW phase locking, reliability and delta firing rate |
| `analysis/kinematics/Kinematics_comparisons.m` | builds the DTW reference step of each task (`mean_all_step_per_task_warped.mat`) |
| `analysis/event_locking/reliability_analysis_updated.m` | reliability statistics |
| `analysis/event_locking/Lolipop.m` | reliability and delta firing rate figures |
| `analysis/step_cycle_phase/Analysis_phase_Lock6.m` | phase-locking figures |
| `analysis/event_locking/Analysis_event_Lock2.m` | histograms of event-lock delays (non-CSn, CSn, all) |
| `analysis/step_cycle_phase/Analysis_stride_mod.m` | stride-modulation / phase-lock analysis and heatmaps, from `matrixes_FR_and_Null_..._DTW.mat` |
| `analysis/event_locking/Heatmap_correl_events.m` | gait-event cross-correlogram heatmaps per mouse and group mean |
| `analysis/optotagging_waveforms/Auto_Cross_correlogram.m` | auto- and cross-correlograms of sorted units |
| `analysis/locomotor_encoding/Correlations_with_multi_params.m` | correlations between table parameters, runway vs ladder (assumes rows 1:109 / 110:208 of the table) |

`functions/` and the root files are the dependencies of these scripts. `database/recording_metadata/Recording_Database.m` is used by `Auto_Cross_correlogram.m`; `functions/venn.m` and `functions/Sankey/` are used by `Analysis_stride_mod.m` and `Analysis_event_Lock2.m`.

## Input from the main pipeline

The main script does not decide which neurons are event-locked. It reads them from the main pipeline's table (`PSTH_onset_*` columns of `No_SS_Cluster_ID_Table`), then computes reliability and delta firing rate on them. The table must already be in the workspace, because its loading is commented out in the script.

It also reads a `PSTH_sign` column (-1 inhibitory, 1 excitatory, per behaviour). The main pipeline does not write this column. Its values equal the sign of the pipeline's z-scored PSTH at the peak of its absolute value (`psth_z` in the PSTH results of run `20260928_111107_onset_n2000`): 680 of 680 values match.

## Running these scripts

These scripts are not yet runnable as is:

- `mean_all_step_per_task_warped.mat` (DTW reference step) and `matrixes_FR_and_Null_iter1_onNOStepsSelection_DTW.mat` (warped firing-rate matrices and nulls, 88 MB, loaded by `Analysis_stride_mod.m`; kept as a reference because regenerating it is slow) are data, not in git. Both are in `results/` of the data package, next to the reference table.
- `project_paths.ini` holds placeholders (`C:\path\to\...`): edit them to your own folders.
- The save of the result table is commented out in the main script.

## Third-party code

`functions/` also contains code written by others, which keeps its own licence: the CircStat functions (`circ_*`), `linspecer`, `stdshade`, `tsvread`, `venn` and the alluvial-flow code in `Sankey/` (adapted from the MATLAB File Exchange submission "Alluvial flow diagram", 66746). `functions/license.txt` is the BSD licence (Copyright 2011, Stephan Koehler) that was shipped with these files. Check the original source of each file before reusing it outside this repository.
