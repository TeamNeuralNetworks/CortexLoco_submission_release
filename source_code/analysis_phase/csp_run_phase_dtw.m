%% CSP_RUN_PHASE_DTW Phase locking of each neuron to the DTW-warped right-limb step cycle.
%
%   [results, longTable] = csp_run_phase_dtw('m0023_s01_runway')
%   [results, longTable] = csp_run_phase_dtw(D, 'save', false)
%   [results, longTable] = csp_run_phase_dtw(D, 'params', csp_params_phase_dtw('n_shuffle', 200))
%
% Port of the phase-locking step of the manuscript analysis (PhaseLock_DTW). Each
% right-limb step, from swing onset to the end of stance, is warped onto a
% reference step by dynamic time warping, so that steps of different duration share
% one phase axis. A neuron is phase locked when its spikes cluster at one phase of
% that cycle more than a time-preserving shuffle of the same spikes does.
%
% This is the only phase-locking analysis of the pipeline. It also reports the
% recording's step-timing variability (cycle_duration_cv), see
% csp_step_cycle_variability.
%
% INPUTS FROM THE DATASET
% The step traces stored in ds.cleanup_v2_legacy.step_traces (X foot position at
% 200 Hz, one per right-limb step, on the legacy time axis), the neuron
% population of the legacy_cleanup_v2 run, and the spikes mapped onto the same
% legacy axis. A Dataset built before step_traces existed has to be rebuilt:
%   csp_build_dataset('<id>', 'rebuild', true)
%
% STEP ORDER. The random shifts are drawn step by step, so the steps are taken in
% the manuscript's order: ascending number of mocap frames, ties keeping detection
% order. The seed of each neuron is derived from the legacy recording number, the
% condition index and the cluster id, exactly as the manuscript did.
%
% OUTPUT (schema 'csp.results.phase_dtw/1')
%   .cluster_ids  N x 1
%   .locking      N x 1 resultant length (Phaselock_metric)
%   .p_value      N x 1 share of shuffles reaching it (Phaselock_metricP)
%   .phase_locked N x 1 logical, p_value < 0.05
%   .preferred_phase N x 1 radians in [0, 2*pi)
%   .zscore       N x 1 (locking - shuffle mean) / shuffle SD
%   .n_spikes     N x 1 spikes inside the steps
%   .shuffle_locking N x n_shuffle shuffled resultants
%   .n_steps      number of right-limb steps used
%   .cycle_duration_cv  step-timing variability of the recording: SD / mean of the
%                 R-swing-to-R-swing cycle durations within one crossing, after
%                 dropping cycles beyond 0.5-2 x the median (.n_cycles of them)
%
% Author: Charlotte Bichara

function [results, longTable] = csp_run_phase_dtw(datasetRef, varargin)
    opts = csp_parse_options( ...
        struct('params', [], 'dataset_params', [], 'save', true), ...
        'csp_run_phase_dtw', varargin);
    if isempty(opts.params);         opts.params = csp_params_phase_dtw(); end
    if isempty(opts.dataset_params); opts.dataset_params = csp_params_dataset(); end
    params = opts.params;

    %% load the Dataset and its step traces
    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);
    fprintf('csp_run_phase_dtw: %s\n', ds.dataset_id);
    runTimer = tic;
    if ~isfield(ds, 'cleanup_v2_legacy') || ~isfield(ds.cleanup_v2_legacy, 'step_traces')
        error('csp_run_phase_dtw:noStepTraces', ...
            ['Dataset %s has no step_traces. Rebuild it:\n' ...
             '  csp_build_dataset(''%s'', ''rebuild'', true)'], ds.dataset_id, ds.dataset_id);
    end
    legacy = ds.cleanup_v2_legacy;
    traces = legacy.step_traces;
    if numel(traces) ~= numel(legacy.step_frames{1})
        error('csp_run_phase_dtw:traceCountMismatch', ...
            '%s: %d step traces for %d right-limb steps.', ...
            ds.dataset_id, numel(traces), numel(legacy.step_frames{1}));
    end

    %% order the steps like the manuscript: ascending length, stable
    [~, order] = sort(legacy.step_frames{1}(:), 'ascend');
    traces = traces(order);
    stepX = {traces.x}';
    stepTime = {traces.time}';
    nSteps = numel(traces);

    %% warping reference of this task
    taskIndex = 1 + strcmpi(ds.condition, 'ladder');
    refStep = csp_load_dtw_reference(params, taskIndex);

    %% neuron population
    if strcmp(params.min_spikes_source, 'legacy_ref_table')
        selectionCounts = csp_legacy_neuron_spike_counts(ds);
    else
        selectionCounts = ds.spike_counts;
    end
    keep = selectionCounts >= params.min_spikes;
    clusterIds = ds.cluster_ids(keep);
    spiketimes = ds.spiketimes(keep);
    nNeurons = numel(clusterIds);
    legacyRecording = csp_legacy_recording_number(ds.recording_id);
    conditionIndex = taskIndex;

    %% per-neuron locking and shuffle null
    locking = nan(nNeurons, 1);
    pValue = nan(nNeurons, 1);
    prefPhase = nan(nNeurons, 1);
    zscore = nan(nNeurons, 1);
    nSpikes = zeros(nNeurons, 1);
    shuffleLocking = nan(nNeurons, params.n_shuffle);
    for n = 1:nNeurons
        % spikes on the legacy time axis, then split by step
        legacySpikes = csp_legacy_concat_spikes(spiketimes{n}, ds.segment_map) + ...
            params.spike_shift_frames / opts.dataset_params.fs_mocap;
        stepSpikes = cell(nSteps, 1);
        for i = 1:nSteps
            inStep = legacySpikes >= traces(i).start_time & legacySpikes <= traces(i).stop_time;
            stepSpikes{i} = legacySpikes(inStep);
        end
        nSpikes(n) = sum(cellfun(@numel, stepSpikes));

        seed = local_make_subseed(params.rng_seed, 'PhaseLock_DTW', ...
            legacyRecording, conditionIndex, clusterIds(n));
        one = csp_phase_dtw_lock(stepX, stepTime, stepSpikes, refStep, ...
            params.n_shuffle, params.min_phase_spikes, seed);
        locking(n) = one.locking;
        pValue(n) = one.p_value;
        prefPhase(n) = one.preferred_phase;
        zscore(n) = one.zscore;
        shuffleLocking(n, :) = one.shuffle_locking(:)';
    end

    %% assemble the results struct
    results = struct();
    results.schema = csp_results_schema('phase_dtw');
    results.dataset_id = ds.dataset_id;
    results.recording_id = ds.recording_id;
    results.condition = ds.condition;
    results.mouse_id = ds.mouse_id;
    results.session_id = ds.session_id;
    results.cluster_ids = clusterIds;
    results.locking = locking;
    results.p_value = pValue;
    results.phase_locked = pValue < 0.05;
    results.preferred_phase = prefPhase;
    results.zscore = zscore;
    results.n_spikes = nSpikes;
    results.shuffle_locking = shuffleLocking;
    results.n_steps = nSteps;

    %% step-timing variability of the recording
    [results.cycle_duration_cv, cycleDurations] = csp_step_cycle_variability(ds, params);
    results.n_cycles = numel(cycleDurations);

    results.provenance = csp_provenance('inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'phase_dtw'));
    results.provenance.dataset_id = ds.dataset_id;
    results.provenance.dataset_provenance = ds.provenance;

    longTable = local_table(results);
    fprintf('csp_run_phase_dtw: %s done in %.1fs -- %d neurons, %d steps, %d phase locked\n', ...
        ds.dataset_id, toc(runTimer), nNeurons, nSteps, nnz(results.phase_locked));

    if opts.save
        csp_write_results('phase_dtw', results, longTable);
    end
end

%% LOCAL_TABLE One row per neuron, the tidy form of the results.
function T = local_table(results)
    n = numel(results.cluster_ids);
    T = table(repmat(string(results.dataset_id), n, 1), results.cluster_ids, ...
        results.locking, results.p_value, results.phase_locked, ...
        results.preferred_phase, results.zscore, results.n_spikes, ...
        'VariableNames', {'dataset_id', 'cluster_id', 'locking', 'p_value', ...
        'phase_locked', 'preferred_phase', 'zscore', 'n_spikes'});
end

%% LOCAL_MAKE_SUBSEED Deterministic per-neuron seed, identical to the manuscript's.
% Each token's bytes feed an FNV-1a mix back to back, no separator between tokens.
function seed = local_make_subseed(baseSeed, varargin)
    hashValue = uint32(baseSeed);
    for valueIndex = 1:numel(varargin)
        value = varargin{valueIndex};
        if ischar(value)
            token = value;
        else
            token = mat2str(value);
        end
        tokenBytes = uint8(token);
        for byteIndex = 1:numel(tokenBytes)
            hashValue = bitxor(hashValue, uint32(tokenBytes(byteIndex)));
            hashValue = uint32(mod(uint64(hashValue) * 16777619, 2^32));
        end
    end
    seed = double(mod(uint64(hashValue), 2^32 - 1));
    if seed == 0
        seed = 1;
    end
end
