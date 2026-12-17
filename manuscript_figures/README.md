# Manuscript figure and number scripts

Scripts behind manuscript panels and in-text numbers that `paper_figures/` does not produce. Each reads existing pipeline runs and reference tables, and writes to `manuscript_figures/figures/`.

Run `csp_startup` first, then run the steps in order: a step reads tables written by earlier ones.

| Step | Script | Manuscript item | Needs |
|---|---|---|---|
| 1 | `csp_fig5g_event_kernel_predictor_event` | Fig. 5g | |
| 1 | `csp_fig5h_event_kernel_unique_r2_vs_lag` | Fig. 5h | |
| 1 | `csp_fig6a_kinematic_rhythmic_example_trace` | Fig. 6a | |
| 1 | `csp_fig6b_onset_vs_kinematics_overlap` | Fig. 6b | |
| 1 | `csp_fig6c_onset_vs_kinematics_ev` | Fig. 6c | |
| 1 | `csp_fig6d_amplitude_tracking_examples` | Fig. 6d | |
| 1 | `csp_fig6e_amplitude_tracking` | Fig. 6e | |
| 1 | `csp_fig6f_kinematic_ev_vs_lag` | Fig. 6f | |
| 1 | `csp_fig6g_encoding_categories` | Fig. 6g, per-neuron table | |
| 1 | `csp_fig3hi4c_reliability` | Fig. 3h, 3i, 4c (bottom), all and optotagged runs | `paper_figures/csp_run_reliability_table` |
| 1 | `csp_edfig3bc_kinematic_correlation` | Ext. Data Fig. 3b, c | |
| 1 | `csp_fig1c_edfig1b_waveforms` | Fig. 1c (average waveform, depths, probe positions), Ext. Data Fig. 1b | waveforms from the frozen table's WF column; 21 units (mouse 0040: 14, mouse 8518: 7) have none |
| 1 | `csp_edfig5c_event_kernel_events_per_neuron` | input to Ext. Data Fig. 5c | |
| 1 | `csp_edfig6_population_ev_table` | input to Ext. Data Fig. 6c-e | |
| 1 | `csp_edfig6a_n_angles_per_neuron` | Ext. Data Fig. 6a | |
| 1 | `csp_edfig6b_joints_by_tracking` | Ext. Data Fig. 6b | |
| 1 | `csp_text_phase_event_per_animal` | input to phase/event overlap text | |
| 2 | `csp_fig5d_psth_by_encoding_category` | input to Fig. 5d overlap | `fig6g_encoding_categories` |
| 2 | `csp_fig6g_stacked_bar` | Fig. 6g | `fig6g_encoding_categories` |
| 2 | `csp_edfig5c_onset_vs_event_kernel_overlap` | Ext. Data Fig. 5c | `fig6g_encoding_categories`, `edfig5c_event_kernel_events_per_neuron` |
| 2 | `csp_edfig6c_population_ev_onset` | Ext. Data Fig. 6c, onset | |
| 2 | `csp_edfig6c_population_ev_kinematics` | Ext. Data Fig. 6c, kinematics | `edfig6_population_ev_table` |
| 2 | `csp_edfig6c_population_ev_lag_stats` | Ext. Data Fig. 6c, statistics | `edfig6_population_ev_table` |
| 2 | `csp_edfig6d_population_ev_onset_vs_kinematics` | Ext. Data Fig. 6d | `edfig6_population_ev_table` |
| 2 | `csp_edfig6e_population_ev_vs_n_predictors` | Ext. Data Fig. 6e | `edfig6_population_ev_table` |
| 2 | `csp_text_phase_event_vs_step_variability` | phase/event overlap vs step variability | `text_phase_event_per_animal` |
| 3 | `csp_fig5d_onset_vs_psth_overlap` | Fig. 5d, overlap | `fig5d_psth_by_encoding_category` |

Each script header gives its former name in `analysis_exploratory/`.

Fig. 5d correlations (EV vs |z| and lag vs lag, all pairs and pairs significant under both methods) are computed by `paper_figures/csp_run_psth_pls_correlation_bar.m`, not here.
