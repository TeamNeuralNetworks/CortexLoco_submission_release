%% CSP_RUN_PSTH Event-locked firing rates for one dataset. Computes. Draws only when asked.
%
%   results = csp_run_psth('m0023_s01_runway')
%   results = csp_run_psth('m0023_s01_runway', 'params', csp_params_psth('n_shuffle', 200))
%   results = csp_run_psth('m0023_s01_runway', 'params', csp_params_psth('legacy_psth', true))
%   [results, longTable] = csp_run_psth('m0023_s01_runway', 'save', false)
%   results = csp_run_psth(D, 'save', false, 'render', true)   % and draw them
%
% Answers: does a neuron fire at a particular moment of the gait cycle?
%
% Trial selection, NaN-segment splitting, step detection and binning all happen
% once, in the Dataset. This function only aligns and summarises, and must not
% re-derive any of them.
%
% OPTIONS
%   'params'          csp_params_psth() struct
%   'dataset_params'  csp_params_dataset() struct
%   'save'            write the artifact (default true)
%   'render'          draw this analysis's manifest figures afterwards, via
%                     csp_show (default false). The figures are drawn from the
%                     returned struct, so the same call works later on a stored
%                     artifact -- nothing here needs the fit to be fresh.
%
% OUTPUT
%   results    schema 'csp.results.psth/4', with .provenance
%     .psth        N x E x K mean rate (Hz) per neuron, event, time bin
%     .psth_null_z  surrogate-standardized z-score used for inference
%     .psth_mode   'modern' or 'legacy_cleanup_v2'
%     .time_ms     1 x K bin centres relative to event onset
%     .n_events    1 x E event counts
%   longTable  tidy: one row per (cluster x event x time bin)
%
% Author: Charlotte Bichara

function [results, longTable] = csp_run_psth(datasetRef, varargin)
    opts = local_parse(varargin{:});
    params = opts.params;
    if ~isfield(params, 'min_spikes_source') || isempty(params.min_spikes_source)
        params.min_spikes_source = 'core';
    end
    params.min_spikes_source = validatestring(params.min_spikes_source, ...
        {'core', 'legacy_ref_table'});
    params.psth_mode = validatestring(params.psth_mode, {'modern', 'legacy_cleanup_v2'});
    if isfield(params, 'legacy_psth') && params.legacy_psth
        params.psth_mode = 'legacy_cleanup_v2';
    end
    if strcmp(params.psth_mode, 'legacy_cleanup_v2')
        legacyParams = local_legacy_params(params);
        legacyDatasetParams = local_legacy_dataset_params(opts.dataset_params);
        [results, longTable] = csp_run_psth_cleanup_v2_compat(datasetRef, ...
            'params', legacyParams, 'dataset_params', legacyDatasetParams, ...
            'save', opts.save);
        fprintf('csp_run_psth: %s used PSTH mode %s\n', ...
            results.dataset_id, results.psth_mode);
        if opts.render
            csp_show(results);
        end
        return
    end
    validBins = {'zero_centered', 'split_around_zero'};
    validNulls = {'segment_circular_shift', 'aligned_trial_circular_shift'};
    validLags = {'z_peak', 'median_centered_psth_peak'};
    params.bin_alignment = validatestring(params.bin_alignment, validBins);
    params.null_method = validatestring(params.null_method, validNulls);
    params.lag_method = validatestring(params.lag_method, validLags);

    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);
    fprintf('csp_run_psth: %s (%s)\n', ds.dataset_id, params.psth_mode);
    runTimer = tic;

    %% select neurons and build the aligned event-locked PSTH
    if strcmp(params.min_spikes_source, 'legacy_ref_table')
        selectionSpikeCounts = csp_legacy_neuron_spike_counts(ds);
    else
        selectionSpikeCounts = ds.spike_counts;
    end
    keep = selectionSpikeCounts >= params.min_spikes;
    if ~any(keep)
        error('csp_run_psth:noNeurons', ...
            'No cluster in %s reaches min_spikes = %d (max is %d).', ...
            ds.dataset_id, params.min_spikes, max(selectionSpikeCounts, [], 'omitnan'));
    end
    spiketimes = ds.spiketimes(keep);
    clusterIds = ds.cluster_ids(keep);
    spikeCounts = selectionSpikeCounts(keep);

    [edges, timeMs] = local_time_grid(params);
    [eventTimes, eventNames, eventAccounting, eventColumns] = ...
        local_event_times(ds, params, edges);

    [psth, nEvents] = csp_psth_profile(spiketimes, eventTimes, edges, params);
    aligned = local_align_spikes(spiketimes, eventTimes, edges);
    occupiedBins = cellfun(@(x) x.n_occupied_bins, aligned);
    eligible = occupiedBins >= params.min_aligned_spike_count;

    %% surrogate null, restricted afterwards to neurons/events meeting the support threshold
    [nullStats, psthNullZ] = local_null(spiketimes, clusterIds, eventTimes, edges, ds, ...
        eventColumns, params, psth);
    if nullStats.computed
        % Preserve the null distribution, but do not assign an inferential result
        % to neuron/event pairs that fail the predeclared support threshold.
        for field = {'p_value', 'p_value_raw', 'p_value_fwer'}
            values = nullStats.(field{1});
            values(~eligible) = NaN;
            nullStats.(field{1}) = values;
        end
    end

    %% peak lag by either estimator, and significance from the corrected null
    [peakAbsZ, zPeakBin] = max(abs(psthNullZ), [], 3, 'omitnan');
    zPeakLagMs = reshape(timeMs(zPeakBin), size(zPeakBin));
    medianCentred = psth - median(psth, 3, 'omitnan');
    [~, ratePeakBin] = max(abs(medianCentred), [], 3, 'omitnan');
    ratePeakLagMs = reshape(timeMs(ratePeakBin), size(ratePeakBin));
    allMissing = all(~isfinite(psthNullZ), 3);
    peakAbsZ(allMissing) = NaN;
    zPeakLagMs(allMissing | ~eligible) = NaN;
    ratePeakLagMs(all(~isfinite(psth), 3) | ~eligible) = NaN;
    if strcmp(params.lag_method, 'z_peak')
        peakLagMs = zPeakLagMs;
    else
        peakLagMs = ratePeakLagMs;
    end
    significant = false(size(eligible));
    if nullStats.computed
        significant = eligible & nullStats.p_value_fwer < nullStats.alpha;
    end

    %% assemble the results struct
    results = struct();
    results.schema       = csp_results_schema('psth');
    results.dataset_id   = ds.dataset_id;
    results.recording_id = ds.recording_id;
    results.condition    = ds.condition;
    results.mouse_id     = ds.mouse_id;
    results.session_id   = ds.session_id;

    results.cluster_ids  = clusterIds;
    results.spike_counts = spikeCounts;
    results.events       = eventNames;
    results.time_ms      = timeMs;
    results.psth         = psth;
    results.psth_null_z  = psthNullZ;
    results.psth_z       = psthNullZ;
    results.psth_z_kind  = 'null';
    results.psth_mode    = params.psth_mode;
    results.n_events     = nEvents;
    results.n_events_total = eventAccounting.total;
    results.n_events_excluded_crop = eventAccounting.excluded_crop;
    results.n_events_excluded_edge = eventAccounting.excluded_edge;
    results.boundaries = eventAccounting.boundaries;
    % Event-aligned spike times, so a raster can be drawn from the artifact alone.
    % Without them the figure layer would have to reopen the Dataset, which the
    % compute/draw boundary forbids.
    results.aligned      = aligned;
    results.aligned_occupied_bins = occupiedBins;
    results.eligible = eligible;
    results.min_aligned_spike_count = params.min_aligned_spike_count;
    results.peak_abs_z = peakAbsZ;
    results.z_peak_lag_ms = zPeakLagMs;
    results.median_centered_psth_peak_lag_ms = ratePeakLagMs;
    results.lag_method = params.lag_method;
    results.peak_lag_ms = peakLagMs;
    results.significant = significant;
    results.null         = nullStats;

    results.provenance = csp_provenance('inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'psth'));
    results.provenance.dataset_id = ds.dataset_id;
    results.provenance.dataset_provenance = ds.provenance;

    longTable = csp_psth_long_table(results);

    fprintf('csp_run_psth: %s done in %.1fs -- %d neurons x %d events (%s onsets), mode=%s\n', ...
        ds.dataset_id, toc(runTimer), numel(clusterIds), numel(eventNames), ...
        mat2str(nEvents), results.psth_mode);

    if opts.save
        csp_write_results('psth', results, longTable);
    end

    % Drawing is delegated to csp_show, which reads the manifest and calls the same
    % csp_fig_* functions csp_make_all_figures would. Nothing is drawn here, so a
    % figure never depends on having just run the fit.
    if opts.render
        csp_show(results);
    end
end

%% LOCAL_PARSE Name/value options: 'params', 'dataset_params', 'save', 'render'.
function opts = local_parse(varargin)
    opts = csp_parse_options( ...
        struct('params', [], 'dataset_params', [], 'save', true, 'render', false), ...
        'csp_run_psth', varargin, csp_no_draw_hint('psth'));
    if isempty(opts.params);         opts.params = csp_params_psth();         end
    if isempty(opts.dataset_params); opts.dataset_params = csp_params_dataset(); end
end

%% LOCAL_LEGACY_PARAMS Map a deliberate whitelist of caller overrides onto the cleanup_v2-compatible defaults.
%
% Several field names are shared between csp_params_psth and
% csp_params_psth_cleanup_v2_compat by coincidence, not by meaning:
% rng_seed (1 vs the legacy 12345), min_spikes (20 vs the legacy 0),
% null_method and lag_method all carry different intent on each side. Copying
% every shared name -- as this used to do -- silently broke cleanup_v2
% reproduction (wrong RNG seed, wrong neuron-inclusion threshold, wrong lag
% definition) despite every field name matching. Only the knobs a caller
% legitimately tunes while staying cleanup_v2-compatible pass through.
function legacyParams = local_legacy_params(params)
    legacyParams = csp_params_psth_cleanup_v2_compat();
    passthrough = {'n_shuffle', 'event_spec', 'window_ms', 'bin_ms', ...
        'smooth_bins', 'min_aligned_spike_count'};
    shared = intersect(fieldnames(params), passthrough);
    for i = 1:numel(shared)
        legacyParams.(shared{i}) = params.(shared{i});
    end
    legacyParams.psth_mode = 'legacy_cleanup_v2';
    legacyParams.legacy_psth = true;
end

%% LOCAL_LEGACY_DATASET_PARAMS Use the canonical Dataset carrying embedded cleanup_v2 metadata.
function datasetParams = local_legacy_dataset_params(datasetParams)
    canonical = csp_params_dataset();
    if isempty(datasetParams)
        datasetParams = canonical;
    elseif ~isequaln(datasetParams, canonical)
        error('csp_run_psth:nonCanonicalLegacyDataset', ...
            ['legacy_cleanup_v2 PSTH now reads the canonical Dataset and its embedded ' ...
             'cleanup_v2_legacy timing payload. Do not pass a custom dataset_params ' ...
             'here; rebuild the canonical Dataset instead.']);
    end
end

%% LOCAL_EVENT_TIMES Onset times (s) per requested event channel.
function [eventTimes, eventNames, accounting, eventColumns] = ...
        local_event_times(ds, params, edges)
    spec = params.event_spec;
    if ischar(spec) || isstring(spec); spec = cellstr(spec); end

    eventNames = spec(:)';
    eventTimes = cell(1, numel(eventNames));
    total = zeros(1, numel(eventNames));
    excluded = zeros(1, numel(eventNames));
    cropped = zeros(1, numel(eventNames));
    eventColumns = zeros(1, numel(eventNames));
    preSamples = ceil(abs(min(0, edges(1))) * ds.sr);
    postSamples = ceil(max(0, edges(end)) * ds.sr);
    cropSamples = local_crop_samples(params, ds.sr);
    cropKeep = csp_segment_interior_mask(ds.segment_id, cropSamples);

    for e = 1:numel(eventNames)
        idx = find(strcmp(ds.event_names, eventNames{e}), 1);
        if isempty(idx)
            error('csp_run_psth:unknownEvent', ...
                'Unknown event ''%s''. Available: %s', ...
                eventNames{e}, strjoin(ds.event_names, ', '));
        end
        eventColumns(e) = idx;
        eventRows = find(ds.event_matrix(:, idx) > 0);
        total(e) = numel(eventRows);
        if total(e) == 0
            error('csp_run_psth:noDetectedEvents', ...
                'Dataset %s has zero ''%s'' events before any crop/support filtering.', ...
                ds.dataset_id, eventNames{e});
        end
        eventRows = eventRows(cropKeep(eventRows));
        cropped(e) = total(e) - numel(eventRows);
        if isempty(eventRows)
            error('csp_run_psth:noEventsAfterCrop', ...
                ['Dataset %s kept zero ''%s'' events after segment_edge_crop_ms = %.0f. ' ...
                 'Lower the crop or inspect the segment boundaries.'], ...
                ds.dataset_id, eventNames{e}, params.segment_edge_crop_ms);
        end
        keep = csp_event_window_mask( ...
            eventRows, ds.ephys_segment_id, preSamples, postSamples);
        excluded(e) = numel(eventRows) - nnz(keep);
        eventRows = eventRows(keep);
        if isempty(eventRows)
            error('csp_run_psth:noEventsWithSupport', ...
                ['Dataset %s kept zero ''%s'' events with complete neural support ' ...
                 'for window [%g, %g] ms. Rebuild the Dataset with larger ephys context.'], ...
                ds.dataset_id, eventNames{e}, edges(1) * 1000, edges(end) * 1000);
        end
        eventTimes{e} = ds.time(eventRows);
    end

    if any(excluded > 0)
        error('csp_run_psth:insufficientEphysContext', ...
            ['%d event(s) lack the complete PSTH neural window. Rebuild the ' ...
             'Dataset with larger ephys context instead of dropping edge events.'], ...
            sum(excluded));
    end

    accounting = struct();
    accounting.total = total;
    accounting.excluded_crop = cropped;
    accounting.excluded_edge = excluded;
    accounting.boundaries = struct( ...
        'n_segments', numel(unique(ds.segment_id(ds.segment_id > 0))), ...
        'pre_samples', preSamples, 'post_samples', postSamples, ...
        'segment_edge_crop_samples', cropSamples, ...
        'segment_edge_crop_ms', cropSamples / ds.sr * 1000);
end

%% LOCAL_CROP_SAMPLES Validate and convert segment_edge_crop_ms to samples.
function cropSamples = local_crop_samples(params, sr)
    cropMs = 0;
    if isfield(params, 'segment_edge_crop_ms')
        cropMs = params.segment_edge_crop_ms;
    end
    if ~isscalar(cropMs) || ~isfinite(cropMs) || cropMs < 0
        error('csp_run_psth:badSegmentEdgeCrop', ...
            'segment_edge_crop_ms must be a finite non-negative scalar, got %s.', ...
            mat2str(cropMs));
    end
    cropSamples = round(cropMs * sr / 1000);
end

%% LOCAL_TIME_GRID Bin edges and bin-centre times (ms) for the chosen alignment.
function [edges, timeMs] = local_time_grid(params)
    binS = params.bin_ms / 1000;
    switch params.bin_alignment
        case 'zero_centered'
            timeMs = params.window_ms(1):params.bin_ms:params.window_ms(2);
            edges = ([timeMs - params.bin_ms / 2, timeMs(end) + params.bin_ms / 2]) / 1000;
        case 'split_around_zero'
            edges = (params.window_ms(1) / 1000):binS:(params.window_ms(2) / 1000);
            timeMs = (edges(1:end-1) + diff(edges) / 2) * 1000;
    end
    if numel(edges) < 2
        error('csp_run_psth:badWindow', ...
            'window_ms %s with bin_ms %g gives fewer than two bin edges.', ...
            mat2str(params.window_ms), params.bin_ms);
    end
    if abs(edges(end) - edges(1) - binS * (numel(edges) - 1)) > 100 * eps
        error('csp_run_psth:nonIntegralWindow', ...
            'window_ms must contain an integer number of bin_ms intervals.');
    end
end

%% LOCAL_ALIGN_SPIKES Spike times relative to each onset, kept for the raster.
function aligned = local_align_spikes(spiketimes, eventTimes, edges)
    nNeurons = numel(spiketimes);
    nEventTypes = numel(eventTimes);
    aligned = cell(nNeurons, nEventTypes);

    for e = 1:nEventTypes
        onsets = eventTimes{e}(:);
        for n = 1:nNeurons
            st = spiketimes{n};
            relTimes = []; trialIdx = [];
            for k = 1:numel(onsets)
                rel = st - onsets(k);
                keep = rel >= edges(1) & rel < edges(end);
                if any(keep)
                    relTimes = [relTimes; rel(keep)];                  %#ok<AGROW>
                    trialIdx = [trialIdx; repmat(k, sum(keep), 1)];    %#ok<AGROW>
                end
            end
            binIndex = discretize(relTimes, edges);
            valid = isfinite(binIndex) & isfinite(trialIdx);
            occupied = unique([trialIdx(valid), binIndex(valid)], 'rows');
            aligned{n, e} = struct('time_s', relTimes, 'event_index', trialIdx, ...
                'n_events', numel(onsets), 'n_occupied_bins', size(occupied, 1));
        end
    end
end

%% LOCAL_NULL Build the selected deterministic surrogate distribution.
function [nullStats, observedNullZ] = local_null(spiketimes, clusterIds, ...
        eventTimes, edges, ds, eventColumns, params, observedRate)
    minShiftSamples = round(params.null_min_shift_ms * ds.sr / 1000);
    cropSamples = local_crop_samples(params, ds.sr);
    nullStats = struct('n_shuffle', params.n_shuffle, 'threshold_z', [], ...
        'threshold_z_raw', [], 'threshold_z_fwer', [], 'p_value', [], ...
        'p_value_raw', [], 'p_value_fwer', [], ...
        'computed', false, 'method', params.null_method, ...
        'alpha', params.null_alpha, 'correction', params.multiple_comparison, ...
        'family_size', 0, ...
        'min_shift_samples', minShiftSamples, 'normalization', 'null', ...
        'null_mean', [], 'null_std', []);
    observedNullZ = nan(size(observedRate));
    if params.n_shuffle < 1
        return
    end
    if params.n_shuffle < 3
        error('csp_run_psth:tooFewShuffles', ...
            'PSTH null inference needs at least 3 shuffles; use 200-1000.');
    end
    if ~strcmp(params.multiple_comparison, 'max_stat_fwer')
        error('csp_run_psth:unknownCorrection', ...
            'Unknown PSTH multiple-comparison correction ''%s''.', ...
            params.multiple_comparison);
    end

    nNeurons = numel(spiketimes);
    nEventTypes = numel(eventTimes);
    nBins = numel(edges) - 1;
    surrogateRates = nan(nNeurons, nEventTypes, nBins, params.n_shuffle);

    stream = RandStream('twister', 'Seed', params.rng_seed);
    fprintf('csp_run_psth: %d %s surrogates', params.n_shuffle, params.null_method);
    switch params.null_method
        case 'segment_circular_shift'
            observedCounts = cellfun(@numel, eventTimes);
            for s = 1:params.n_shuffle
                surrogateTimes = csp_psth_surrogate_events( ...
                    ds, eventColumns, edges, stream, minShiftSamples, cropSamples);
                if ~isequal(cellfun(@numel, surrogateTimes), observedCounts)
                    error('csp_run_psth:surrogateCountChanged', ...
                        'Circular shifting changed the number of event centres.');
                end
                surrogateRates(:, :, :, s) = csp_psth_profile( ...
                    spiketimes, surrogateTimes, edges, params);
                if mod(s, 10) == 0; fprintf('.'); end
            end
        case 'aligned_trial_circular_shift'
            surrogateRates = local_trial_surrogates( ...
                spiketimes, clusterIds, eventTimes, edges, params);
    end
    fprintf(' done\n');

    [observedNullZ, inference, nullMean, nullStd] = ...
        csp_psth_null_from_rates(observedRate, surrogateRates, params.null_alpha);
    nullStats.null_mean = nullMean;
    nullStats.null_std = nullStd;
    nullStats.threshold_z_raw = inference.threshold_raw;
    nullStats.threshold_z_fwer = inference.threshold_fwer;
    nullStats.p_value_raw = inference.p_value_raw;
    nullStats.p_value_fwer = inference.p_value_fwer;
    nullStats.family_size = inference.family_size;
    % Primary fields are corrected so older consumers cannot silently use raw tests.
    nullStats.threshold_z = inference.threshold_fwer;
    nullStats.p_value = inference.p_value_fwer;
    nullStats.computed = true;
    nullStats.n_bins = nBins;
end

%% LOCAL_TRIAL_SURROGATES Legacy null: independent within-window rotations of each aligned trial.
function rates = local_trial_surrogates(spiketimes, clusterIds, eventTimes, edges, params)
    % Independent within-window rotations of every aligned trial (legacy null
    % construction), with stable neuron/event-specific random streams.
    nN = numel(spiketimes); nE = numel(eventTimes); nB = numel(edges) - 1;
    rates = nan(nN, nE, nB, params.n_shuffle);
    binWidth = mean(diff(edges));
    for n = 1:nN
        for e = 1:nE
            onsets = eventTimes{e}(:);
            if isempty(onsets); continue; end
            trials = zeros(numel(onsets), nB);
            for k = 1:numel(onsets)
                rel = spiketimes{n} - onsets(k);
                keep = rel >= edges(1) & rel < edges(end);
                trials(k, :) = histcounts(rel(keep), edges);
            end
            seed = local_seed(params.rng_seed, clusterIds(n), e);
            stream = RandStream('twister', 'Seed', seed);
            for s = 1:params.n_shuffle
                shifted = zeros(size(trials));
                for k = 1:size(trials, 1)
                    shifted(k, :) = circshift(trials(k, :), [0, randi(stream, nB) - 1]);
                end
                trace = mean(shifted, 1) / binWidth;
                rates(n, e, :, s) = smoothdata(trace, 'gaussian', params.smooth_bins, 'omitnan');
            end
        end
    end
end

%% LOCAL_SEED Simple bounded integer mixer: reproducible across MATLAB sessions and loop order.
function seed = local_seed(baseSeed, clusterId, eventIndex)
    v = mod(uint64(baseSeed) * 1664525 + uint64(abs(round(clusterId))) * 1013904223 + ...
        uint64(eventIndex) * 69069, uint64(2^32 - 2));
    seed = double(v + 1);
end
