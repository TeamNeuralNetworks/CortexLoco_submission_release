%% CSP_RUN_PSTH_CLEANUP_V2_COMPAT Reproduce cleanup_v2 EventLockedPSTH.
%
%   [results, longTable] = csp_run_psth_cleanup_v2_compat(datasetRef)
%
% This compatibility runner intentionally reproduces legacy choices: one
% 81-bin window centred at zero, three-bin Gaussian smoothing, independent
% circular rotation of each aligned row, population null SD, and a max-|z|
% threshold corrected over time only. On top of that legacy decision,
% params.peak_width_gate_bins (default 2, see csp_params_psth_cleanup_v2_compat.m)
% additionally requires the accepted peak to be at least that many bins wide
% at half-max -- see csp_psth_peak_width_gate.m.
%
% params.null_width_gate_bins (default 2) is a genuinely joint alternative
% to the two-stage decision above: instead of filtering the amplitude-only
% test after the fact, it folds the same width criterion into the null
% itself (every shuffle's own tallest width-qualifying peak, not just its
% tallest bin), so the resulting threshold is calibrated against amplitude
% AND width together -- see csp_psth_event_locked_null.m and
% csp_psth_widest_qualifying_peak.m. Validated against a synthetic null
% (tests/csp_test_psth_joint_null.m: ~5% false-positive rate, correctly
% rejects a narrow single-bin artifact, correctly detects a wide bump). When
% > 0 this IS what results.significant reflects (results.
% peak_width_gate_significant still records what params.peak_width_gate_bins
% alone would have decided, for comparison); 0 falls back to the two-stage
% decision above.
%
% WHAT THE REPORTED PEAK AND NULL DESCRIBE UNDER THE JOINT NULL
% When the joint null decides, everything reported beside the decision comes
% from that same test, so score, threshold, p-value and lag never describe
% two different peaks or two different rules:
%   peak_abs_z       significant pairs: |z| of the accepted width-qualifying
%                    peak (not the trace's tallest bin, which can be a narrow
%                    spike the rule rejected); other pairs: unchanged
%   peak_lag_ms      significant pairs: that same peak's lag
%   null.threshold_z the joint threshold that decided; the amplitude-only one
%                    is kept as null.threshold_z_amplitude
%   null.p_value     the joint statistic's p-value; the amplitude-only one is
%                    kept as null.p_value_amplitude
% A non-significant pair can still have a single bin above threshold_z: that
% is a peak narrower than the minimum width, exactly what the rule rejects.
%
% Author: Charlotte Bichara

function [results, longTable] = csp_run_psth_cleanup_v2_compat(datasetRef, varargin)
    opts = csp_parse_options(struct('params', [], 'dataset_params', [], ...
        'save', true, 'capture_aligned', false), ...
        'csp_run_psth_cleanup_v2_compat', varargin);
    if isempty(opts.params)
        opts.params = csp_params_psth_cleanup_v2_compat();
    end
    if isempty(opts.dataset_params)
        opts.dataset_params = csp_params_dataset();
    elseif ~isequaln(opts.dataset_params, csp_params_dataset())
        error('csp_run_psth_cleanup_v2_compat:nonCanonicalDataset', ...
            ['cleanup_v2 compatibility now reads the canonical Dataset and its embedded ' ...
             'cleanup_v2_legacy timing payload. Do not pass a custom dataset_params here.']);
    end
    params = opts.params;
    params.lag_method = validatestring(params.lag_method, ...
        {'median_centered_psth_peak', 'z_peak'});
    validateattributes(params.peak_width_gate_bins, {'numeric'}, {'scalar', 'nonnegative'});
    validateattributes(params.null_width_gate_bins, {'numeric'}, {'scalar', 'nonnegative'});
    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);

    if params.bin_ms ~= 1000 / ds.sr
        error('csp_run_psth_cleanup_v2_compat:binMismatch', ...
            'Compatibility bin_ms must equal the Dataset bin size.');
    end
    offsets = round(params.window_ms(1) / params.bin_ms): ...
        round(params.window_ms(2) / params.bin_ms);
    timeMs = offsets * params.bin_ms;
    nBins = numel(offsets);

    % cleanup_v2 gates inclusion on numSPK_allsteps (spikes within step windows
    % only), not the whole-recording ds.spike_counts -- see
    % csp_legacy_neuron_spike_counts.m.
    selectionSpikeCounts = csp_legacy_neuron_spike_counts(ds);
    keepNeuron = selectionSpikeCounts >= params.min_spikes;
    clusterIds = ds.cluster_ids(keepNeuron);
    spiketimes = ds.spiketimes(keepNeuron);
    spikeTotals = selectionSpikeCounts(keepNeuron);
    [eventTimes, eventNames, nEvents, nEventsTotal, validSegments, timeEnd] = ...
        local_legacy_events(ds, params);
    legacyRecording = local_legacy_recording(ds.recording_id);
    conditionIndex = 1 + strcmpi(ds.condition, 'ladder');

    nNeurons = numel(clusterIds);
    nEventsShown = numel(eventNames);
    psth = nan(nNeurons, nEventsShown, nBins);
    z = nan(nNeurons, nEventsShown, nBins);
    threshold = nan(nNeurons, nEventsShown);
    psthLag = nan(nNeurons, nEventsShown);
    psthSig = false(nNeurons, nEventsShown);
    occupiedBins = zeros(nNeurons, nEventsShown);
    pValueVariance = nan(nNeurons, nEventsShown);
    pValuePeak = nan(nNeurons, nEventsShown);
    % Experimental: params.null_width_gate_bins folds the SAME tallest-first
    % width-qualifying peak search csp_psth_peak_width_gate.m applies
    % post-hoc into the null itself (see local_event_locked and
    % csp_psth_widest_qualifying_peak.m), so the threshold is calibrated
    % against a genuinely joint amplitude+width null rather than amplitude
    % alone. Off (0) by default and additive only: results.significant is
    % untouched either way, these land in results.joint_null_* alongside it
    % for direct comparison.
    jointThreshold = nan(nNeurons, nEventsShown);
    jointPeakZ = nan(nNeurons, nEventsShown);
    jointSig = false(nNeurons, nEventsShown);
    jointLagMs = nan(nNeurons, nEventsShown);
    jointP = nan(nNeurons, nEventsShown);
    alignedRaster = cell(nNeurons, nEventsShown);
    if opts.capture_aligned
        alignedInputs = cell(nNeurons, nEventsShown);
        legacySpikeCounts = cell(nNeurons, 1);
    end

    fprintf('csp_run_psth_cleanup_v2_compat: %s (%s) -- %d x %d x %d shuffles', ...
        ds.dataset_id, 'legacy_cleanup_v2', nNeurons, nEventsShown, params.n_shuffle);
    edges = (0:params.bin_ms / 1000:timeEnd)';
    for n = 1:nNeurons
        legacySpikes = csp_legacy_concat_spikes(spiketimes{n}, ds.segment_map);
        spikeCounts = histcounts(legacySpikes, [edges; Inf])';
        if opts.capture_aligned
            legacySpikeCounts{n} = spikeCounts;
        end
        for e = 1:nEventsShown
            [aligned, keep] = csp_legacy_aligned_matrix(eventTimes{e}, edges, ...
                offsets, spikeCounts, validSegments);
            alignedRaster{n, e} = local_raster_from_counts( ...
                aligned, timeMs, nEvents(e));
            if opts.capture_aligned
                alignedInputs{n, e} = aligned;
            end
            seed = local_make_subseed(params.rng_seed, 'EventLockedPSTH', ...
                legacyRecording, conditionIndex, clusterIds(n), e);
            stream = RandStream('twister', 'Seed', seed);
            [psth(n, e, :), z(n, e, :), threshold(n, e), ...
                pValueVariance(n, e), pValuePeak(n, e), ...
                jointThreshold(n, e), jointPeakZ(n, e), jointSig(n, e), jointLagMs(n, e), ...
                jointP(n, e)] = ...
                csp_psth_event_locked_null(local_compact_rows(aligned, keep), params, stream, timeMs);
            if nnz(aligned > 0) >= params.min_aligned_spike_count
                occupiedBins(n, e) = nnz(aligned > 0);
                observed = reshape(psth(n, e, :), 1, []);
                centeredObserved = observed - median(observed);
                [~, psthPeakBin] = max(abs(centeredObserved));
                psthLag(n, e) = timeMs(psthPeakBin);
                psthSig(n, e) = max(abs(reshape(z(n, e, :), 1, []))) > threshold(n, e);
            else
                occupiedBins(n, e) = nnz(aligned > 0);
            end
        end
        if mod(n, 5) == 0; fprintf('.'); end
    end
    fprintf(' done\n');

    [peakZ, peakBin] = max(abs(z), [], 3, 'omitnan');
    zPeakLagMs = reshape(timeMs(peakBin), size(peakBin));
    allMissing = all(~isfinite(z), 3);
    peakZ(allMissing) = NaN;
    zPeakLagMs(allMissing) = NaN;
    eligible = occupiedBins >= params.min_aligned_spike_count;
    zPeakLagMs(~eligible) = NaN;
    if strcmp(params.lag_method, 'z_peak')
        selectedLag = zPeakLagMs;
    else
        selectedLag = psthLag;
    end

    results = struct();
    results.schema = csp_results_schema('psth');
    results.dataset_id = ds.dataset_id;
    results.recording_id = ds.recording_id;
    results.condition = ds.condition;
    results.mouse_id = ds.mouse_id;
    results.session_id = ds.session_id;
    results.cluster_ids = clusterIds;
    results.spike_counts = spikeTotals;
    results.events = eventNames;
    results.time_ms = timeMs;
    results.psth = psth;
    results.psth_z = z;
    results.psth_null_z = z;
    results.psth_z_kind = 'null';
    results.psth_mode = 'legacy_cleanup_v2';
    results.psth_units = sprintf('spikes_per_%gms_bin', params.bin_ms);
    results.n_events = nEvents;
    results.n_events_total = nEventsTotal;
    results.n_events_excluded_crop = zeros(size(nEvents));
    results.n_events_excluded_edge = nEventsTotal - nEvents;
    results.aligned = alignedRaster;
    results.peak_abs_z = peakZ;
    results.peak_lag_ms = selectedLag;
    results.z_peak_lag_ms = zPeakLagMs;
    results.median_centered_psth_peak_lag_ms = psthLag;
    results.lag_method = params.lag_method;
    results.peak_lag_definition = ...
        'argmax_abs(smoothed_psth_minus_median), cleanup_v2 TL_time_psth';
    results.significant = psthSig;
    results.aligned_occupied_bins = occupiedBins;
    results.eligible = eligible;
    results.min_aligned_spike_count = params.min_aligned_spike_count;
    % threshold_z_fwer/p_value_fwer are NaN, not a duplicate of the raw value:
    % this correction ('max_abs_over_time_per_neuron_event', see params.correction)
    % only maximises over TIME within one neuron x event, same as
    % threshold_z_raw/p_value_raw. No dataset-wide max-statistic over neurons x
    % events is ever computed under legacy_cleanup_v2, so a "_fwer" field would
    % otherwise carry the raw per-cell value under a name that, for modern PSTH
    % (csp_psth_null_statistics.m), means a real cross-neuron family-wise
    % correction. results.significant/p_value already carry legacy's own
    % correct (uncorrected-across-neurons) decision; do not read _fwer here.
    results.null = struct('computed', true, 'method', params.null_method, ...
        'n_shuffle', params.n_shuffle, 'threshold_z', threshold, ...
        'threshold_z_raw', threshold, 'threshold_z_fwer', nan(size(threshold)), ...
        'p_value', pValuePeak, 'p_value_raw', pValuePeak, ...
        'p_value_fwer', nan(size(pValuePeak)), 'p_value_variance', pValueVariance, ...
        'p_value_peak', pValuePeak, 'alpha', 0.05, ...
        'normalization', 'null', 'correction', params.correction, ...
        'family_size', nBins);
    results.boundaries = struct('sample_centres', true, ...
        'segment_edge_crop_ms', abs(params.window_ms(1)), ...
        'n_time_samples', nBins);

    % Experimental joint amplitude+width null (params.null_width_gate_bins,
    % default 2): folds the SAME tallest-first width-qualifying peak search
    % as params.peak_width_gate_bins below into the null itself, rather than
    % filtering an already-decided amplitude-only significance call
    % afterward -- see csp_psth_event_locked_null.m and
    % csp_psth_widest_qualifying_peak.m. Recorded here regardless; whether it
    % actually DRIVES results.significant is decided below, after the
    % post-hoc gate, so both decisions stay available for comparison.
    results.joint_null_significant = jointSig;
    results.joint_null_threshold_z = jointThreshold;
    results.joint_null_peak_z = jointPeakZ;
    results.joint_null_peak_lag_ms = jointLagMs;
    results.joint_null_p_value = jointP;
    results.null_width_gate_bins = params.null_width_gate_bins;

    % Post-hoc half-max-width gate: a one-bin noise spike and a genuinely
    % sustained modulation of the same height are otherwise equally
    % "significant". Tries the tallest peak first, falling back to the
    % next-best qualifying local peak rather than excluding a pair outright
    % just because its single tallest bin happens to be narrow -- see
    % csp_psth_peak_width_gate.m. Always computed and recorded under its own
    % name (peak_width_gate_significant) when requested, independent of
    % whether the joint null below ends up driving results.significant.
    if params.peak_width_gate_bins > 0
        gated = csp_psth_peak_width_gate(results, params.peak_width_gate_bins * params.bin_ms);
        results.peak_width_gate_significant = gated.significant;
        results.significant = gated.significant;
        results.peak_width_ms = gated.peak_width_ms;
        results.accepted_peak_lag_ms = gated.accepted_peak_lag_ms;
        results.accepted_peak_z = gated.accepted_peak_z;
        results.min_peak_width_ms = gated.min_peak_width_ms;
        % A fallback can accept a different bin than the trace's own global
        % |z| max, so keep the reported peak lag consistent with whichever
        % peak actually earned the decision.
        keptViaFallback = gated.significant & isfinite(gated.accepted_peak_lag_ms);
        results.peak_lag_ms(keptViaFallback) = gated.accepted_peak_lag_ms(keptViaFallback);
        results.z_peak_lag_ms(keptViaFallback) = gated.accepted_peak_lag_ms(keptViaFallback);
    end

    % The joint null, when active, is now the PRIMARY decision -- takes
    % precedence over the post-hoc gate above, since a genuinely joint
    % amplitude+width calibration (see csp_psth_event_locked_null.m) is the
    % more principled test once both exist. peak_width_gate_significant above
    % still records what the post-hoc-gate-only decision would have been, for
    % comparison; results.significant itself now reflects whichever rule is
    % actually configured to decide it.
    if params.null_width_gate_bins > 0
        results.significant = jointSig;
        keptViaJointNull = jointSig & isfinite(jointLagMs);
        results.peak_lag_ms(keptViaJointNull) = jointLagMs(keptViaJointNull);
        results.z_peak_lag_ms(keptViaJointNull) = jointLagMs(keptViaJointNull);

        %% report the peak and the null that actually decided
        % The accepted peak's |z| goes with its lag, and the threshold and
        % p-value are the joint test's, so a reader comparing score against
        % threshold, or ranking a neuron's events by score, sees the same
        % rule that made the call (see WHAT THE REPORTED PEAK AND NULL
        % DESCRIBE in the header). The amplitude-only values stay available.
        results.peak_abs_z(keptViaJointNull) = jointPeakZ(keptViaJointNull);
        results.null.threshold_z_amplitude = results.null.threshold_z;
        results.null.p_value_amplitude = results.null.p_value;
        results.null.threshold_z = jointThreshold;
        results.null.threshold_z_raw = jointThreshold;
        results.null.p_value = jointP;
        results.null.p_value_raw = jointP;
    end

    if opts.capture_aligned
        results.compatibility_audit = struct('aligned_inputs', {alignedInputs}, ...
            'event_times', {eventTimes}, 'histogram_edges', edges, ...
            'valid_time_segments', validSegments, ...
            'spike_counts', {legacySpikeCounts});
    end
    results.provenance = csp_provenance('inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'psth_cleanup_v2_compat'));
    results.provenance.dataset_id = ds.dataset_id;
    results.provenance.dataset_provenance = ds.provenance;

    longTable = csp_psth_long_table(results);
    if opts.save
        csp_write_results('psth', results, longTable);
    end
end

%% LOCAL_RASTER_FROM_COUNTS Raster payload reconstructed from legacy 10-ms bins.
function raster = local_raster_from_counts(aligned, timeMs, nEvents)
    timeS = zeros(0, 1);
    eventIndex = zeros(0, 1);
    for row = 1:size(aligned, 1)
        counts = aligned(row, :);
        if ~any(isfinite(counts)); continue; end
        for bin = find(counts > 0)
            count = round(counts(bin));
            timeS = [timeS; repmat(timeMs(bin) / 1000, count, 1)]; %#ok<AGROW>
            eventIndex = [eventIndex; repmat(row, count, 1)]; %#ok<AGROW>
        end
    end
    raster = struct('time_s', timeS, 'event_index', eventIndex, ...
        'n_events', nEvents, 'time_resolution_ms', median(diff(timeMs)));
end

%% LOCAL_LEGACY_EVENTS The exact legacy event times and trial ordering payload.
function [eventTimes, names, keptCounts, totalCounts, validSegments, timeEnd] = ...
        local_legacy_events(ds, params)
    names = params.event_spec;
    if ~isfield(ds, 'cleanup_v2_legacy')
        error('csp_run_psth_cleanup_v2_compat:legacyDataMissing', ...
            ['Dataset lacks exact cleanup_v2 timing metadata. Rebuild it with ' ...
             'the current csp_build_dataset before running compatibility mode.']);
    end
    legacy = ds.cleanup_v2_legacy;
    eventTimes = cell(1, numel(names));
    keptCounts = zeros(1, numel(names));
    totalCounts = zeros(1, numel(names));
    for e = 1:numel(names)
        col = find(strcmp(ds.event_names, names{e}), 1);
        if isempty(col)
            error('csp_run_psth_cleanup_v2_compat:unknownEvent', ...
                'Unknown event ''%s''.', names{e});
        end
        values = legacy.event_times{col}(:);
        lengths = legacy.step_frames{col}(:);
        [~, order] = sort(lengths, 'ascend');
        eventTimes{e} = values(order);
        totalCounts(e) = numel(values);
        if totalCounts(e) == 0
            error('csp_run_psth_cleanup_v2_compat:noDetectedEvents', ...
                'cleanup_v2 metadata for %s has zero ''%s'' events.', ds.dataset_id, names{e});
        end
        inside = csp_legacy_windows_inside_segments(eventTimes{e}, ...
            abs(params.window_ms(1)) / 1000, params.window_ms(2) / 1000, ...
            legacy.valid_time_segments);
        keptCounts(e) = nnz(inside);
        if keptCounts(e) == 0
            error('csp_run_psth_cleanup_v2_compat:noEventsWithSupport', ...
                ['cleanup_v2 metadata for %s kept zero ''%s'' events inside the valid ' ...
                 'legacy support windows.'], ds.dataset_id, names{e});
        end
    end
    validSegments = legacy.valid_time_segments;
    timeEnd = legacy.time_end;
end

%% LOCAL_COMPACT_ROWS Pack the valid events at the top, for the shuffle null only.
%
% local_event_locked draws one randi() per row every shuffle even when the row
% is all-NaN, so which random shift lands on which event depends on that
% event's physical row index, not on its validity. cleanup_v2 packs the valid
% rows upward immediately before calling EventLockedPSTH (commit 82da456,
% restoring the layout used before 91c68b9 switched the shared helper to
% positional rows for the reliability analysis' sake), so the compat runner
% has to pack them too or the null desyncs for the same seed.
%
% The row COUNT is preserved -- freed rows stay NaN at the bottom -- so the
% number of randi() draws per shuffle is unchanged; only the pairing of draw
% to event moves.
function compacted = local_compact_rows(aligned, keep)
    compacted = nan(size(aligned));
    compacted(1:nnz(keep), :) = aligned(keep, :);
end

%% LOCAL_LEGACY_RECORDING Numeric recording identifier used by legacy seeding.
%
% cleanup_v2 seeded on the ordinal "recNNN" index from source_folder (its
% params.psth.recordings.loco/ladder lookup), not on the mouse/session id
% embedded in recording_id -- those are different numbers (e.g. m0022_s01 is
% legacy recording 1, from source_folder 'rec001_mouse0022_session01').
function recording = local_legacy_recording(recordingId)
    row = csp_recording_row(recordingId);
    token = regexp(row.source_folder{1}, '^rec(\d+)_', 'tokens', 'once');
    if isempty(token)
        error('csp_run_psth_cleanup_v2_compat:badRecordingId', ...
            'Could not derive a numeric legacy seed token from source_folder ''%s''.', ...
            row.source_folder{1});
    end
    recording = str2double(token{1});
end

%% LOCAL_MAKE_SUBSEED Deterministic cleanup_v2-identical per-cell/event seed.
%
% Byte-for-byte match of cleanup_v2's local_make_subseed: each token's bytes
% feed the FNV-1a mix back-to-back with no separator between tokens, and the
% final seed is reduced mod (2^32 - 1) with a zero guard.
function seed = local_make_subseed(baseSeed, varargin)
    hashValue = uint32(baseSeed);
    for valueIndex = 1:numel(varargin)
        token = local_seed_token(varargin{valueIndex});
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

%% LOCAL_SEED_TOKEN Stable string form for the legacy deterministic seed payload.
function token = local_seed_token(value)
    if ischar(value)
        token = value;
    elseif isstring(value)
        token = char(value);
    else
        token = mat2str(value);
    end
end