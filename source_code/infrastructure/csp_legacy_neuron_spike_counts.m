%% CSP_LEGACY_NEURON_SPIKE_COUNTS Per-neuron numSPK_allsteps, looked up from the frozen reference table.
%
%   counts = csp_legacy_neuron_spike_counts(ds)
%
% Returns one count per ds.cluster_ids, read from bridge/data/Ref_table_260909.mat's
% numSPK_allsteps column -- cleanup_v2's own spike count restricted to right-side
% step windows, used there as the >=20-spikes neuron-inclusion rule (see
% locomotor_analysis_config.m's cluster_spike_threshold in the cleanup_v2 branch).
%
% THIS IS A LOOKUP, NOT A REPRODUCTION. cleanup_v2 counts spikes inside each
% right-side full step (R-swing onset to its paired R-stance end). The modern
% dataset builder's step-boundary detector (csp_segment_behaviour.m) reproduces
% cleanup_v2's step COUNT exactly, but not every step's exact frame boundaries --
% deriving numSPK_allsteps from ds.cleanup_v2_legacy directly, the same way
% csp_run_psth_cleanup_v2_compat.m derives everything else, gets only ~70% of
% neurons to match this table exactly (validated 2026-08-18 against 4 datasets,
% 61 neurons). Until the step detector itself is verified frame-for-frame against
% cleanup_v2, this table lookup is the only exact source for this quantity.
%
% Clusters with no matching Ref_table row (mouse/recording/condition/cluster_id)
% get NaN, which fails any >= threshold comparison -- unmatched neurons are
% excluded by default rather than silently passed.
%
% Author: Charlotte Bichara

function counts = csp_legacy_neuron_spike_counts(ds)
    arguments
        ds struct
    end

    %% load the reference table once per session
    persistent cachedTable
    if isempty(cachedTable)
        p = csp_paths();
        refPath = fullfile(p.dataRoot, 'bridge', 'data', 'Ref_table_260909.mat');
        loaded = load(refPath, 'No_SS_Cluster_ID_Table');
        cachedTable = loaded.No_SS_Cluster_ID_Table;
    end
    ref = cachedTable;

    %% restrict to this dataset's (mouse, legacy recording, condition) rows
    legacyRecording = csp_legacy_recording_number(ds.recording_id);
    rowMask = strcmp(ref.Mouse, ds.mouse_id) & ref.Recording == legacyRecording & ...
        strcmpi(ref.Behavior, csp_legacy_condition_label(ds.condition));
    rows = ref(rowMask, :);

    %% one count per cluster, NaN where the reference table has no matching row
    counts = nan(numel(ds.cluster_ids), 1);
    for n = 1:numel(ds.cluster_ids)
        rowIdx = find(rows.Cluster_ID == ds.cluster_ids(n), 1);
        if ~isempty(rowIdx)
            counts(n) = rows.numSPK_allsteps(rowIdx);
        end
    end
end
