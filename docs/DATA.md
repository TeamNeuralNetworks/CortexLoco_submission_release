# Data

What is stored on disk, where, and why. This is the data-side counterpart to [ARCHITECTURE.md](ARCHITECTURE.md): that page describes the code layers and the compute/figure boundary; this page describes what each stage of that pipeline actually writes, and which of it is the authoritative record versus a disposable, regenerable view.

This page describes the frozen data package that accompanies the manuscript (`source/`, `bridge/`, the frozen inputs under `results/`, and `manifests/`), and what the pipeline generates from it. The deposited package holds the authoritative raw subset and the frozen inputs only: the Datasets, runs, tables and figures listed below are rebuilt by the pipeline and are not deposited. The migration history at the bottom of this page is kept for context.

## The three layers, and where they sit in the pipeline

ARCHITECTURE.md's pipeline is `source/ -- ingest --> Dataset -- analyse --> Results -- draw --> figures`. Three of those four stages are authoritative data; the fourth is not:

| Pipeline stage | On disk under `data_root` (e.g. `D:\data_package`) | Authoritative? |
|---|---|---|
| raw source | `source/recordings/<recording_key>/` | yes -- the minimal raw subset |
| `Dataset` | `results/data/datasets/<dataset_id>/dataset.mat` | yes -- the canonical aligned input layer |
| `Results` | `results/runs/<run_id>/data/<analysis>/...` (or `results/data/analyses/...` outside a run) | yes -- the canonical analysis output layer |
| figures | `results/runs/<run_id>/figures/...`, `results/figures/...` | no -- disposable, redrawn from `Results` on demand |

`recording_key` (`rec001`, `rec008`, ...) is a folder-naming convenience used only under `source/recordings/` and in the copy manifests below; `dataset_id` and `recording_id` (`m<mouse>_s<session>[_<condition>]`) are the identifiers used everywhere else, per ARCHITECTURE.md's Identifiers section. `csp_source_folder` is the only function that maps a canonical id onto a `source/` folder name; no other code sees `recording_key`.

Most `Results` and figures are written inside a `results/runs/<timestamp>_<label>/` folder rather than directly under `results/data/analyses/` -- see ARCHITECTURE.md's "Where the data lives" section for why `csp_begin_run` redirects output there. The layers above stay authoritative regardless of which physical run folder a given artifact lives in; nothing about the boundary depends on run folders.

## What each layer contains

### `source/`

The authoritative raw subset: only the files needed to rebuild a `Dataset`, nothing else. For each selected recording root:

- `params.py`, `spike_times.npy`, `spike_templates.npy`, `spike_clusters.npy` (if present), `amplitudes.npy`, `channel_positions.npy`, `templates.npy`, `whitening_mat_inv.npy` -- read by `loadKSdir`
- `cluster_group.tsv` or `cluster_groups.csv` -- read by `csp_read_sorted_spikes`
- `ttl_mocap.mat` plus the selected mocap `Analysis_<mouse>_<session>_<trial>.xlsx` files -- read by `csp_build_dataset`

An optional `optional_raw_ephys/` sibling layer exists for the continuous acquisition files that fed Kilosort, kept separate from `source/recordings/` and populated only if the goal expands from "reproduce the analysis" to "support re-sorting from scratch". It is not required for anything currently in this pipeline; the 9 selected recordings would add roughly 12.5 GiB if included (estimated from Kilosort metadata -- sample rate, channel count, dtype, spike-time span -- not from mounted raw `.dat` files).

### `Dataset` (`results/data/datasets/<dataset_id>/dataset.mat`)

The authoritative analysis input layer: one canonical `dataset.mat` per `dataset_id`, schema `csp.dataset/3`, built by `csp_build_dataset`. A plain struct with stable field names, so it is readable independently of the code that wrote it:

| Group | Fields |
|---|---|
| identity | `dataset_id`, `recording_id`, `condition`, `mouse_id`, `session_id` |
| time base | `time`, `sr`, `bin_size`, `validTimeSegments`, `segment_map`, `segment_id`, `trial_id`, `ephys_segment_id`, `ephys_trial_id` |
| behaviour | `signal_names`, `signal_matrix`, `event_names`, `event_matrix` |
| legacy timing | `cleanup_v2_legacy` (`event_times`, `step_frames`, `first_step`, `valid_time_segments`, `time_end`) |
| spikes | `cluster_ids`, `cluster_quality`, `cluster_selection`, `spiketimes`, `spike_counts` |
| trial accounting | `trials_requested`, `trials_used`, `trials_missing`, `trials_no_steps`, `ttl_trial_offset` |
| provenance | `code_sha`, `code_dirty`, `created`, `matlab_version`, `host`, params snapshot, `params_id`, a SHA-256 per input file |

Cleanup_v2-compatible timing is embedded in this same file (`cleanup_v2_legacy`) rather than kept as a second Dataset variant. Trial accounting is explicit: seven mocap trials were absent when `source/` was copied, each is declared in `config/csp_recording_registry.m` as `trials_known_missing`, and `csp_build_dataset` errors on any missing trial that is not declared, so a lost file cannot silently shrink the analysed set.

### `Results` (`results/runs/<run_id>/data/<analysis>/...`)

The authoritative analysis output layer. Every artifact carries `dataset_id`, `params_id`, `code_sha`, `input_hashes`, and a full parameter snapshot -- see ARCHITECTURE.md's artifact contract for the complete provenance rule. Each result is saved twice: `results.mat` (the nested struct) and `results_long.tsv` (tidy long form, one row per unit of inference). Downstream statistics, group figures, and paper panels query the tidy table; nothing mutates a shared cluster table in place.

### Figures

Rendered PNGs under `results/runs/<run_id>/figures/...` or `results/figures/...`. Not authoritative: every figure is redrawn from a `Results` artifact by `csp_make_all_figures` or `csp_show`, so a figures folder can be deleted and regenerated freely.

## Provenance manifests

The copy from the acquisition volume into `source/` is itself recorded, under `manifests/`:

| File | Contents |
|---|---|
| `recording_manifest.tsv` | one row per unique recording root (10 rows: 9 recordings + header) -- mouse/session/condition, slot number, source and destination paths, trial count |
| `trial_manifest.tsv` | one row per selected mocap trial (125 rows: 124 trials + header) |
| `checksums.sha256.tsv` | a SHA-256 per copied file |
| `dependency_versions.tsv` | the git SHA of this repo and of `external/spikes` / `external/npy-matlab` at copy time |
| `missing_files.tsv` | mocap trials that were absent at copy time (the same set `csp_build_dataset` requires to be declared as `trials_known_missing`) |
| `opto_manifest.tsv` | the laser-event files copied for each recording |
| `frozen_inputs.tsv` | the frozen inputs of `results/` (below): SHA-256, origin and the code that reads each one |
| `copy_summary.json` | counts and total size of the copy (9 recordings; 117 of the 124 selected mocap trials present, 7 missing) |
| `code_snapshot/` | a frozen copy of the analysis code as it stood at copy time |

## Frozen inputs

Three files under `results/` are not rebuilt from `source/`; they come from the original analyses and are read as they are (`manifests/frozen_inputs.tsv` records their origin):

| File | Read by | Role |
|---|---|---|
| `results/eventlock_psth_table_4eventsPAPER2.mat` | `csp_load_reference_table` | the event-locking reference table (one row per neuron and task, with the average waveform and the coordinates of each neuron) |
| `results/matrixes_FR_and_Null_iter1_onNOStepsSelection_DTW.mat` | `csp_load_phase_matrices` | the firing-rate and null matrices of the phase-locking comparison |
| `results/mean_all_step_per_task_warped.mat` | `csp_load_dtw_reference` | the reference step of each task for the DTW warping |

The DTW reference was built from an earlier step selection than the analysed one (pause and recording-edge steps were re-selected afterwards, as stated by the authors); its inputs are not in the package and it is used as frozen. In addition, `bridge/data/Ref_table_260909.mat` (see below) is a frozen input of the legacy neuron-inclusion rule.

There is no separate `dataset_manifest.tsv` or `results_manifest.tsv`: that role is filled by the `provenance` field written into every `Dataset` and `Results` artifact directly (schema, git SHA, params snapshot, input hashes -- ARCHITECTURE.md's artifact contract), rather than by a central table listing them. Per-artifact provenance travels with the artifact and cannot go stale relative to a separate manifest.

## Retired intermediate files

The old pipeline's caches -- `mocap_table_cache.mat`, `behaviour_cache/`, `eventlock_pls_source.mat`, `eventlock_psth_table.mat` -- are no longer produced or read. `Dataset` supersedes all of them: it is built from `source/` alone and carries its own provenance, so no intermediate layer is left to go stale. They are not part of the package, and nothing in `source/`, `datasets/`, or `results/` depends on them. (The frozen `eventlock_psth_table_4eventsPAPER2.mat` above is a different file, read as a reference table.)

**One exception, not retired: the cleanup-era cluster table.** As of 2026-09-09 the frozen reference is `<data_root>/bridge/data/Ref_table_260909.mat` (`No_SS_Cluster_ID_Table`, superseding `Ref_table_260901.mat` and `Ref_table_260817.mat`). It is the starting point for `csp_augment_reference_table`, which every `csp_run_onset_batch` / `csp_run_kinematics_batch` call feeds into: each run reads the most recent `Ref_table_*.mat` across every `results/runs/*/tables/` folder (or this frozen source, the first time), adds that run's per-neuron model columns (`PLS2_onset_*`, `PLS2_kin_*`, etc.), and writes the updated copy into its own run folder -- never overwriting the frozen source or any other run's snapshot.

## Current scope

9 unique sorted-spike recording roots, 7 mice, 2 conditions (Runway, Ladder), 124 selected mocap trial files, 13 condition-specific analysis entries:

| Recording | Mouse | Session | Used for | Selected trials |
|---|---:|---:|---|---|
| `rec001` | `0022` | `01` | runway slot 1 | `4:13` |
| `rec008` | `0026` | `01` | runway slot 2 | `[2 3 6 7 8 10]` |
| `rec010` | `0026` | `03` | ladder slot 2 | `[4 7 10 13 14 15 16]` |
| `rec016` | `0031` | `02` | runway slot 3, ladder slot 3 | runway `[1:6 9:13]`, ladder `[21:25 30:31]` |
| `rec018` | `0041` | `02` | runway slot 4, ladder slot 4 | runway `[4:11 13 15:18 20]`, ladder `[24 25 27:29 31:34]` |
| `rec019` | `0023` | `01` | runway slot 5 | `[1:7 10]` |
| `rec020` | `0023` | `03` | ladder slot 5 | `1:16` |
| `rec021` | `0040` | `02` | runway slot 6, ladder slot 6 | runway `1:12`, ladder `13:21` |
| `rec023` | `8518` | `03` | runway slot 7, ladder slot 7 | runway `[1:5 7:10]`, ladder `21:26` |

This is the current content of `recording_manifest.tsv` / `trial_manifest.tsv` and `config/csp_recording_registry.m`; it will drift from either source if a recording is added or dropped, so treat this table as a snapshot rather than re-deriving scope from it.

## What was deliberately left out of the freeze

Full raw broadband electrophysiology binaries, `concatenated_signals` trees, unused mocap trials, unused recording roots, figure PDFs as authoritative assets, and the retired intermediate caches above. If raw acquisition data needs archiving later, that belongs in a separate archive with a different purpose; if the pre-sorting acquisition layer is ever needed, it goes in `optional_raw_ephys/`, kept separate from `source/`.

## Migration history

The freeze was built in five phases, phases 3-5 matching the code layers directly:

1. Freeze the analysis commit, the selected recordings/trials, the `external/` dependency versions, and the parameter preset (`paper2026`). Output: the manifests above.
2. Copy only the raw files `source/` needs (listed above) into `source/recordings/<recording_key>/`, with checksums.
3. Build one `dataset.mat` per recording x condition from that copy (`csp_build_dataset`, `csp_paths.ini` pointed at the copied `source/` tree). All 13 datasets were rebuilt from `source/` and compared against the previous pipeline's outputs, from the original acquisition volume: identical bin counts, zero difference in signal matrices, event matrices, and segment boundaries. The check itself has since been retired along with the inputs it needed; this sentence is the result.
4. Run PSTH and PLS from `Dataset` inputs only, saving `results.mat` + `results_long.tsv` per `dataset_id x params_id`; `csp_save_artifact` refuses to write if provenance fields are missing.
5. Generate every figure from `results/` only, computing nothing.

The freeze is valid if all four hold: `source/` alone rebuilds every `dataset.mat`; `datasets/` alone rebuilds every `results.mat`; `results/` alone rebuilds every paper figure; no figure-regeneration step touches raw source. `tests/csp_test_layer_invariants.m` checks the code side of this by grep; there is no equivalent automated check on the data side, so it should be re-verified by hand after any large-scale reprocessing.
