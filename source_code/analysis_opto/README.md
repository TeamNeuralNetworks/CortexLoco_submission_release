# analysis_opto

Optotagging: which sorted units are directly light-activated, and how they relate to each other. Port of `legacy_code/functions/check_optotagging.m` and `legacy_code/analysis/optotagging_waveforms/Auto_Cross_correlogram.m`.

| File | Purpose |
|---|---|
| `csp_run_optotagging.m` | per recording: laser-evoked 0.1 ms PSTH, first-spike latency and jitter, response reliability, then tagged / indirect / inhibited per unit |
| `csp_run_correlograms.m` | auto-correlogram of every good unit and cross-correlograms of each tagged seed unit against the indirect (laser-responsive, untagged) units |

Reads the laser onsets through `source_data_ingestion/csp_read_opto_events.m` (`sorted_spikes/EventOpto.mat`, in samples for every recording but `m0041_s02`, which was saved in seconds) and the curated good units through `csp_read_sorted_spikes`. No Dataset is involved: the laser trains live on the recording's ephys clock. Criteria are in `config/csp_params_optotagging.m`.

The correlogram itself is `statistics/csp_correlogram.m` (pure; counts identical to the manuscript script's all-against-all loop, `tests/csp_test_correlogram.m`). The script took one hand-picked tagged unit of a perturbation recording that is not in the package; `csp_run_correlograms` takes `'seed_clusters'` to reproduce a choice by cluster id.

Checked against the reference table: every unit's `optotagging` flag is reproduced (`tests/csp_test_optotagging.m`).
