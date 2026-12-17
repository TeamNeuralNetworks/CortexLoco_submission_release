%% CSP_RUN_RELIABILITY Trial-by-trial response reliability and delta firing rate, as the manuscript measured them.
%
%   [results, table] = csp_run_reliability('m0023_s03_ladder', psthResults)
%
% Port of the reliability block of Analysis_kinematic_vs_ephys_v5_eventLockPSTH3_PSTHobs.m
% (legacy_code/). No PSTH is fitted and no surrogate is drawn: this consumes
% an existing legacy-mode PSTH Results struct and re-aligns the same neurons to
% the same events, then asks, per event, whether the neuron fired differently
% inside a window around its response lag than in the two flanking windows.
%
% AXIS. Reliability is computed on the legacy axis without segments that hold
% no step event (params.drop_segments_without_events, default true), as in the
% manuscript's corrected analysis. The PSTH, its lags and its significance stay
% on the Dataset's own legacy axis; only the reliability uses the corrected one.
%
% SIGN. An excitatory event (positive z at the PSTH peak) succeeds on a step
% when the window rate exceeds the flanking rate; an inhibitory one (negative
% z) succeeds when it is lower and still positive. Delta firing rate is the
% window rate minus the flanking mean, kept only for steps of the neuron's own
% sign.
%
% FIRST STEPS. Steps that follow a pause (first steps) are analysed apart:
%   reliability_ratio              % of successful steps, first steps excluded
%   reliability_ratio_first_step   % of successful steps, first steps only
%   reliability_ratio_all_steps    % of successful steps, all valid steps
%   delta_window                   per-step delta FR, first steps excluded
%   delta_window_first_step        per-step delta FR, first steps only
%   mean_delta_window_all_steps    mean delta FR over all valid steps
%
% ONLY neurons with at least one significant behaviour appear, matching
% cleanup_v2's `if any(dotplot_sig(clu,:)==1)` gate.
%
% ROW ORDER. cleanup_v2's PSTH sorts events by step length before aligning;
% this analysis uses ds.cleanup_v2_legacy's own detection (time) order, exactly
% as cleanup_v2's block reads events_values_time_ordered rather than
% events_values. The first-after-pause flags are stored in that same order, so
% the two stay index-for-index aligned.
%
% WHAT MAPS TO WHAT. cleanup_v2 built two parallel sets of variables from one
% loop; here they are one row set plus an index:
%
%   rows selected by .best_event_rows      the script's per-neuron "of best" set
%     .event_index                           group / eventGroup
%     .z_signed                              Z_Best
%     .reliability_ratio                     reliabilityRatio_of_best
%     .reliability_ratio_first_step          reliabilityRatioFS_of_best
%     .n_first_step                          NumFirstStep
%     .delta_window                          deltaWindow_of_best
%     .delta_window_first_step               deltaWindowFS_of_best
%     .spike_rate_per_event                  spikeCountPerEvent
%
%   all rows                                the script's "all significant" set
%     .event_index                           eventGroupAllSig
%     .z_signed                              Z_BestAllSig
%     .reliability_ratio_all_steps           reliabilityRatioAllSig
%     .mean_delta_window_all_steps           Mean_deltaWindowAllSig
%     .spike_rate_per_event                  spikeCountPerAllEventSig
%
% cleanup_v2 computed the two sets in separate loops over the same inputs, so
% the winning event's numbers are identical in both; computing each row once
% here cannot disagree with itself the way two transcriptions can.
%
% NOT PORTED. cleanup_v2's block also (a) called EventLockedWindowReliability
% and discarded every output, so nothing here depends on it, and (b) computed a
% foot-height kinematic control (kinCorrPos_r/kinCorrVel_r) that no reliability
% figure consumes and that needs the 200 Hz mocap trace on the legacy
% concatenated axis, which the Dataset does not carry.
%
% Author: Charlotte Bichara

function [results, longTable] = csp_run_reliability(datasetRef, psthResults, varargin)
    opts = csp_parse_options(struct('params', [], 'dataset_params', [], ...
        'save', true), 'csp_run_reliability', varargin);
    if isempty(opts.params); opts.params = csp_params_reliability(); end
    if isempty(opts.dataset_params)
        opts.dataset_params = csp_params_dataset();
    elseif ~isequaln(opts.dataset_params, csp_params_dataset())
        error('csp_run_reliability:nonCanonicalDataset', ...
            ['Reliability now reads the canonical Dataset and its embedded ' ...
             'cleanup_v2_legacy timing payload. Do not pass a custom dataset_params here.']);
    end
    params = opts.params;

    %% require a legacy-mode PSTH result for this same dataset
    if ~strcmp(psthResults.schema, csp_results_schema('psth'))
        error('csp_run_reliability:badPsthSchema', ...
            'Expected %s, got %s.', csp_results_schema('psth'), psthResults.schema);
    end
    if ~strcmp(psthResults.psth_mode, 'legacy_cleanup_v2')
        error('csp_run_reliability:notLegacyPsth', ...
            ['Reliability re-aligns the same rows cleanup_v2 legacy PSTH ' ...
             'aligned, so it needs psth_mode ''legacy_cleanup_v2''; got ''%s''.'], ...
            psthResults.psth_mode);
    end
    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);
    if ~strcmp(ds.dataset_id, psthResults.dataset_id)
        error('csp_run_reliability:datasetMismatch', ...
            'Dataset %s does not match PSTH Results %s.', ...
            ds.dataset_id, psthResults.dataset_id);
    end
    if ~isfield(ds, 'cleanup_v2_legacy') || ~isfield(ds.cleanup_v2_legacy, 'first_step')
        error('csp_run_reliability:legacyDataMissing', ...
            ['Dataset carries no per-step first-after-pause flags. Rebuild it: ' ...
             'csp_build_dataset(''%s'', ''rebuild'', true).'], ds.dataset_id);
    end
    legacy = ds.cleanup_v2_legacy;

    %% rebuild the legacy time axis, leaving out segments that have no step event
    psthParams = psthResults.provenance.params;
    binMs = psthParams.bin_ms;
    offsets = round(psthParams.window_ms(1) / binMs):round(psthParams.window_ms(2) / binMs);
    segmentMap = ds.segment_map;
    if params.drop_segments_without_events
        [legacy, segmentMap] = local_drop_eventless_segments(legacy, segmentMap);
    end
    edges = (0:binMs / 1000:legacy.time_end)';

    % bin centres computed as the manuscript script does, (offset * bin) * 1000,
    % rather than read back from the PSTH results: the two differ in the last
    % floating-point digit, which moves a window edge by one bin at some lags
    binCentresMs = (offsets * (binMs / 1000)) * 1000;

    eventColumns = local_event_columns(ds, psthResults.events);
    [inDataset, datasetRow] = ismember(psthResults.cluster_ids, ds.cluster_ids);
    if ~all(inDataset)
        error('csp_run_reliability:clusterMismatch', ...
            'PSTH reports %d cluster(s) the Dataset does not contain.', nnz(~inDataset));
    end

    thresholdZ = psthResults.null.threshold_z;

    %% one row per (neuron, significant behaviour)
    R = local_empty_rows();
    bestRows = zeros(0, 1);
    nNeurons = numel(psthResults.cluster_ids);
    fprintf('csp_run_reliability: %s -- %d neurons', ds.dataset_id, nNeurons);
    for n = 1:nNeurons
        significant = logical(psthResults.significant(n, :));
        if ~any(significant); continue; end

        spikeCounts = histcounts(csp_legacy_concat_spikes( ...
            ds.spiketimes{datasetRow(n)}, segmentMap), [edges; Inf])';

        % cleanup_v2 picks the "winning" behaviour by margin over threshold and
        % restricts the choice to behaviours that passed the significance gate:
        % without the -Inf, max() can land on a data-starved behaviour whose
        % z-scores were numerically unstable.
        deltaZ = abs(psthResults.peak_abs_z(n, :)) - abs(thresholdZ(n, :));
        deltaZ(~significant) = -Inf;
        [~, bestEvent] = max(deltaZ);

        for e = find(significant)
            % signed z at the PSTH peak: its sign says excitatory or inhibitory
            zTrace = reshape(psthResults.psth_z(n, e, :), 1, []);
            [~, peakBin] = max(abs(zTrace));
            row = local_event_row(ds, legacy, eventColumns(e), spikeCounts, ...
                edges, offsets, binCentresMs, ...
                psthResults.peak_lag_ms(n, e), ...
                zTrace(peakBin) < 0, params);
            row.cluster_id = psthResults.cluster_ids(n);
            row.event_index = e;
            row.is_best_event = (e == bestEvent);
            row.peak_abs_z = psthResults.peak_abs_z(n, e);
            row.threshold_z = thresholdZ(n, e);
            row.delta_z = deltaZ(e);
            row.z_signed = zTrace(peakBin);
            R(end + 1) = orderfields(row, local_row_template()); %#ok<AGROW>
            if row.is_best_event
                bestRows(end + 1, 1) = numel(R); %#ok<AGROW>
            end
        end
        if mod(n, 5) == 0; fprintf('.'); end
    end
    fprintf(' done (%d rows, %d neurons kept)\n', numel(R), numel(bestRows));

    %% assemble the results struct
    results = struct();
    results.schema = csp_results_schema('reliability');
    results.dataset_id = psthResults.dataset_id;
    results.recording_id = psthResults.recording_id;
    results.condition = psthResults.condition;
    results.mouse_id = psthResults.mouse_id;
    results.session_id = psthResults.session_id;
    results.events = psthResults.events;
    results.window_ms = params.window_ms;
    results.window_duration_s = params.window_duration_s;
    results.adjacent_windows_ms = ...
        [params.window_ms, params.adjacent_window_multiplier * params.window_ms];
    results.cluster_id = local_column(R, 'cluster_id');
    results.event_index = local_column(R, 'event_index');
    results.is_best_event = logical(local_column(R, 'is_best_event'));
    results.best_event_rows = bestRows;
    results.lag_ms = local_column(R, 'lag_ms');
    results.z_signed = local_column(R, 'z_signed');
    results.peak_abs_z = local_column(R, 'peak_abs_z');
    results.threshold_z = local_column(R, 'threshold_z');
    results.delta_z = local_column(R, 'delta_z');
    results.n_events = local_column(R, 'n_events');
    results.n_valid_events = local_column(R, 'n_valid_events');
    results.n_first_step = local_column(R, 'n_first_step');
    results.reliability_ratio = local_column(R, 'reliability_ratio');
    results.reliability_ratio_first_step = ...
        local_column(R, 'reliability_ratio_first_step');
    results.reliability_ratio_all_steps = ...
        local_column(R, 'reliability_ratio_all_steps');
    results.mean_delta_window_all_steps = ...
        local_column(R, 'mean_delta_window_all_steps');
    results.is_inhibitory = logical(local_column(R, 'is_inhibitory'));
    results.spike_rate_per_event = local_cells(R, 'spike_rate_per_event');
    results.delta_window = local_cells(R, 'delta_window');
    results.delta_window_first_step = local_cells(R, 'delta_window_first_step');

    provParams = struct('reliability', params, ...
        'psth_params_id', psthResults.provenance.params_id);
    results.provenance = csp_provenance('inputs', {}, 'params', provParams, ...
        'params_id', csp_params_id(provParams, 'reliability'));
    results.provenance.dataset_id = ds.dataset_id;
    results.provenance.dataset_provenance = ds.provenance;
    results.provenance.psth = psthResults.provenance;

    longTable = local_table(results);
    if opts.save
        csp_write_results('reliability', results, longTable);
    end
end

%% LOCAL_DROP_EVENTLESS_SEGMENTS Remove segments with no step event from the legacy axis.
%
% The Dataset's legacy axis keeps every segment, including those that only
% contain an edge step. The manuscript's reliability script skips them, which
% shifts every later event by a fraction of a bin. This rebuilds the axis
% without those segments, moving the event times and spikes with it. The PSTH
% itself is untouched: only the reliability is computed on this axis.
function [legacy, segmentMap] = local_drop_eventless_segments(legacy, segmentMap)
    segments = legacy.valid_time_segments;
    nSegments = size(segments, 1);
    allEvents = cell2mat(cellfun(@(x) x(:), legacy.event_times(:), 'UniformOutput', false));

    %% find the segments that contain at least one event
    hasEvent = arrayfun(@(i) any(allEvents >= segments(i, 1) - 1e-9 & ...
        allEvents <= segments(i, 2) + 1e-9), 1:nSegments);

    % nothing to drop: keep the Dataset's axis exactly as it is
    if all(hasEvent)
        return
    end

    %% lay the kept segments end to end
    duration = [segmentMap.source_duration];
    newStart = zeros(1, nSegments);
    keptTime = 0;
    for i = 1:nSegments
        newStart(i) = keptTime;
        if hasEvent(i); keptTime = keptTime + duration(i); end
    end

    %% move each event by the time removed before its segment
    for c = 1:numel(legacy.event_times)
        t = legacy.event_times{c}(:);
        for k = 1:numel(t)
            i = find(t(k) >= segments(:, 1) - 1e-9 & t(k) <= segments(:, 2) + 1e-9, 1);
            t(k) = t(k) - (segments(i, 1) - newStart(i));
        end
        legacy.event_times{c} = t;
    end
    legacy.valid_time_segments = ...
        [newStart(hasEvent)', newStart(hasEvent)' + duration(hasEvent)'];

    %% end of the axis: the manuscript script puts one mocap sample between joined segments
    % The Dataset's time_end already carries (nSegments - 1) of those samples.
    % The grid edges are built as 0:bin:time_end and MATLAB's colon rounds
    % each edge from both ends of the range, so an event sitting exactly on a
    % bin edge lands in the neighbouring bin if time_end is off by that gap.
    if nSegments > 1
        mocapStep = round((legacy.time_end - segments(end, 2)) / (nSegments - 1) * 200) / 200;
    else
        mocapStep = 0;
    end
    legacy.time_end = keptTime + (nnz(hasEvent) - 1) * mocapStep;
    segmentMap = segmentMap(hasEvent);
end

%% LOCAL_EVENT_COLUMNS Map the PSTH event names onto Dataset event columns.
function columns = local_event_columns(ds, names)
    columns = zeros(1, numel(names));
    for e = 1:numel(names)
        col = find(strcmp(ds.event_names, names{e}), 1);
        if isempty(col)
            error('csp_run_reliability:unknownEvent', ...
                'Dataset has no event named ''%s''.', names{e});
        end
        columns(e) = col;
    end
end

%% LOCAL_EVENT_ROW Reliability of one neuron against one behaviour.
%
% Rows stay at their original event index here (no compaction): unlike the
% shuffle null there is no per-row random draw to keep in step, and
% spike_rate_per_event has to line up with the event list for a caller to say
% which event a rate belongs to.
function row = local_event_row(ds, legacy, column, spikeCounts, edges, offsets, ...
        binCentresMs, lagMs, isInhibitory, params)
    eventTimes = legacy.event_times{column}(:);
    firstStep = logical(legacy.first_step{column}(:));
    if numel(firstStep) ~= numel(eventTimes)
        error('csp_run_reliability:firstStepMismatch', ...
            ['%s event column %d has %d event(s) but %d first-step flag(s). ' ...
             'Rebuild the Dataset.'], ds.dataset_id, column, ...
            numel(eventTimes), numel(firstStep));
    end
    [aligned, keep] = csp_legacy_aligned_matrix(eventTimes, edges, offsets, ...
        spikeCounts, legacy.valid_time_segments);

    w = params.window_ms;
    m = params.adjacent_window_multiplier;
    windowDuration = params.window_duration_s;

    row = local_row_template();

    % Excluded events stay NaN here rather than being dropped, so column j of
    % spike_rate_per_event is always event j. cleanup_v2 closes this interval on
    % both ends, one bin wider than the half-open response window below; both
    % divide by the same windowDuration, and both are reproduced as they were.
    cols = binCentresMs >= (lagMs - w) & binCentresMs <= (lagMs + w);
    row.spike_rate_per_event = sum(aligned(:, cols), 2)' / windowDuration;

    % Everything from here uses only fully-valid rows. Letting NaN rows through
    % would silently count them as failures, because NaN > 1 is false in MATLAB
    % rather than NaN.
    alignedValid = aligned(keep, :);
    firstStepValid = firstStep(keep);
    colsWindow = binCentresMs >= (lagMs - w)     & binCentresMs < (lagMs + w);
    colsLeft   = binCentresMs >= (lagMs - m * w) & binCentresMs < (lagMs - w);
    colsRight  = binCentresMs >= (lagMs + w)     & binCentresMs < (lagMs + m * w);
    rateWindow = sum(alignedValid(:, colsWindow), 2) / windowDuration;
    rateLeft   = sum(alignedValid(:, colsLeft), 2)   / windowDuration;
    rateRight  = sum(alignedValid(:, colsRight), 2)  / windowDuration;

    rateAdjacent = (rateLeft + rateRight) / 2;
    rateAdjacent(rateAdjacent < params.min_adjacent_rate_hz) = params.min_adjacent_rate_hz;
    ratio = (rateWindow ./ rateAdjacent)';
    delta = (rateWindow - rateAdjacent)';

    % A step succeeds when the window rate is above the flanking rate
    % (excitatory) or below it but still positive (inhibitory); delta firing
    % rate keeps only steps of that same sign.
    if isInhibitory
        success = ratio < 1 & ratio > 0;
        keepDelta = delta < 0;
    else
        success = ratio > 1;
        keepDelta = delta > 0;
    end
    firstStepValid = firstStepValid(:)';

    row.lag_ms = lagMs;
    row.n_events = numel(eventTimes);
    row.n_valid_events = nnz(keep);
    row.n_first_step = sum(firstStepValid);
    row.is_inhibitory = isInhibitory;

    % first steps are analysed apart from the others
    row.reliability_ratio = 100 * mean(success(~firstStepValid), 'omitnan');
    row.reliability_ratio_first_step = 100 * mean(success(firstStepValid), 'omitnan');
    row.delta_window = delta(~firstStepValid & keepDelta);
    row.delta_window_first_step = delta(firstStepValid & keepDelta);

    % and all valid steps together, for the "all significant events" summary
    row.reliability_ratio_all_steps = 100 * mean(success, 'omitnan');
    row.mean_delta_window_all_steps = mean(delta(keepDelta));
end

%% LOCAL_ROW_TEMPLATE One row with every field present, so field order cannot drift.
function row = local_row_template()
    row = struct('cluster_id', NaN, 'event_index', NaN, 'is_best_event', false, ...
        'lag_ms', NaN, 'z_signed', NaN, 'peak_abs_z', NaN, 'threshold_z', NaN, ...
        'delta_z', NaN, 'n_events', NaN, 'n_valid_events', NaN, ...
        'n_first_step', NaN, 'reliability_ratio', NaN, ...
        'reliability_ratio_first_step', NaN, 'reliability_ratio_all_steps', NaN, ...
        'mean_delta_window_all_steps', NaN, 'is_inhibitory', false, ...
        'spike_rate_per_event', {{}}, 'delta_window', {{}}, ...
        'delta_window_first_step', {{}});
end

%% LOCAL_EMPTY_ROWS The empty row set carrying that same schema.
function R = local_empty_rows()
    R = local_row_template();
    R(1) = [];
end

%% LOCAL_COLUMN One scalar field of the row set as a column vector.
function values = local_column(R, name)
    if isempty(R)
        values = zeros(0, 1);
        return
    end
    values = [R.(name)]';
end

%% LOCAL_CELLS One per-event field of the row set as a column cell array.
function values = local_cells(R, name)
    if isempty(R)
        values = cell(0, 1);
        return
    end
    values = {R.(name)}';
end

%% LOCAL_TABLE Tidy long form: one row per neuron x significant behaviour.
function T = local_table(results)
    n = numel(results.cluster_id);
    eventName = strings(n, 1);
    for i = 1:n
        eventName(i) = string(results.events{results.event_index(i)});
    end
    T = table( ...
        repmat(string(results.dataset_id), n, 1), ...
        repmat(string(results.recording_id), n, 1), ...
        repmat(string(results.condition), n, 1), ...
        repmat(string(results.mouse_id), n, 1), ...
        repmat(string(results.session_id), n, 1), ...
        results.cluster_id, eventName, results.event_index, ...
        results.is_best_event, results.lag_ms, results.z_signed, ...
        results.peak_abs_z, results.threshold_z, results.delta_z, ...
        results.n_events, results.n_valid_events, results.n_first_step, ...
        results.reliability_ratio, results.reliability_ratio_first_step, ...
        results.reliability_ratio_all_steps, results.mean_delta_window_all_steps, ...
        results.is_inhibitory, ...
        'VariableNames', {'dataset_id', 'recording_id', 'condition', ...
        'mouse_id', 'session_id', 'cluster_id', 'event', 'event_index', ...
        'is_best_event', 'lag_ms', 'z_signed', 'peak_abs_z', 'threshold_z', ...
        'delta_z', 'n_events', 'n_valid_events', 'n_first_step', ...
        'reliability_ratio', 'reliability_ratio_first_step', ...
        'reliability_ratio_all_steps', 'mean_delta_window_all_steps', ...
        'is_inhibitory'});
end
