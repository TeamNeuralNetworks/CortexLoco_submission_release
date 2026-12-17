%% CSP_PSTH_QUIET_BOUTS Find quiet boundaries and retain onset diagnostic data.
%
% A qualifying pre-onset bout contains a continuous body-speed run below the
% declared threshold for at least quiet_min_s, with no more than
% quiet_max_event_gap_s between the run and the first requested event. The
% post-offset search is symmetric. Anticipatory pairs are positive, significant
% PSTH peaks before time zero for an event occurring in the first event bin of
% that segment -- "significant" per RESULTS' own null decision
% (results.significant if present, else results.null.p_value_fwer <
% results.null.alpha; see LOCAL_ANTICIPATORY below), which is max-stat FWER
% under modern PSTH but an uncorrected peak-vs-percentile call under
% legacy_cleanup_v2 -- not FWER-corrected in that mode, despite the name of the
% fallback field this reads.
%
% Author: Charlotte Bichara

function quiet = csp_psth_quiet_bouts(ds, results, keep, params)
    arguments
        ds struct
        results struct
        keep (:,1) logical
        params struct
    end

    %% resolve the signal and event columns this diagnostic needs
    requiredSignals = {'back1_x', 'back1_y', 'back1_z', ...
        'right_foot_x', 'left_foot_x'};
    signalCols = zeros(1, numel(requiredSignals));
    for i = 1:numel(requiredSignals)
        hit = find(strcmp(ds.signal_names, requiredSignals{i}), 1);
        if isempty(hit)
            error('csp_psth_quiet_bouts:missingSignal', ...
                'Dataset %s has no %s signal.', ds.dataset_id, requiredSignals{i});
        end
        signalCols(i) = hit;
    end

    eventCols = zeros(1, numel(results.events));
    for e = 1:numel(results.events)
        hit = find(strcmp(ds.event_names, results.events{e}), 1);
        if isempty(hit)
            error('csp_psth_quiet_bouts:missingEvent', ...
                'Dataset %s has no %s event.', ds.dataset_id, results.events{e});
        end
        eventCols(e) = hit;
    end

    %% initialize the output struct
    quiet = struct();
    quiet.criteria = struct('quiet_min_s', params.quiet_min_s, ...
        'quiet_max_event_gap_s', params.quiet_max_event_gap_s, ...
        'speed_threshold', params.quiet_speed_threshold, ...
        'anticipatory_definition', ...
        'positive pre-zero peak with max-stat FWER p < alpha');
    quiet.onset = local_empty_onset();
    quiet.offset = local_empty_offset();
    quiet.n_segments = numel(ds.segment_map);

    dt = ds.bin_size;
    minBins = ceil(params.quiet_min_s / dt);
    maxGapBins = floor(params.quiet_max_event_gap_s / dt);
    smoothBins = max(1, round(0.05 / dt));
    keptSpikes = ds.spiketimes(keep);

    %% scan every segment for a qualifying quiet run before/after its events
    for s = 1:numel(ds.segment_map)
        map = ds.segment_map(s);
        rows = map.row_start:map.row_stop;
        events = ds.event_matrix(rows, eventCols);
        eventRows = find(any(events > 0, 2));
        if isempty(eventRows); continue; end

        position = ds.signal_matrix(rows, signalCols(1:3));
        position = movmean(position, smoothBins, 1, 'omitmissing');
        speed = [0; sqrt(sum(diff(position, 1, 1).^2, 2)) / dt];
        isQuiet = isfinite(speed) & speed < params.quiet_speed_threshold;
        runs = local_runs(isQuiet);

        firstRow = eventRows(1);
        lastRow = eventRows(end);
        pre = local_pre_run(runs, firstRow, minBins, maxGapBins);
        post = local_post_run(runs, lastRow, minBins, maxGapBins);

        if ~isempty(pre)
            firstChannels = find(events(firstRow, :) > 0);
            onset = local_onset_record(ds, results, keptSpikes, map, rows, ...
                speed, signalCols, eventCols, firstRow, firstChannels, pre, params);
            quiet.onset(end+1) = onset;
        end
        if ~isempty(post)
            lastChannels = find(events(lastRow, :) > 0);
            quiet.offset(end+1) = struct('trial', map.trial, 'segment_id', s, ...
                'last_event_names', {results.events(lastChannels)}, ...
                'quiet_after_s', size(post, 2) * dt, ...
                'event_to_quiet_gap_s', (post(1) - lastRow - 1) * dt);
        end
    end

    quiet.n_quiet_before = numel(quiet.onset);
    quiet.n_quiet_after = numel(quiet.offset);
end

%% LOCAL_ONSET_RECORD Assemble one pre-onset quiet-bout diagnostic record.
function onset = local_onset_record(ds, results, keptSpikes, map, rows, ...
        speed, signalCols, eventCols, firstRow, firstChannels, pre, params)
    firstGlobalRow = rows(firstRow);
    eventTime = ds.time(firstGlobalRow);
    preS = min(params.quiet_view_pre_s, (firstRow - 1) * ds.bin_size);
    postS = min(params.quiet_view_post_s, (numel(rows) - firstRow) * ds.bin_size);
    viewLocal = max(1, firstRow - round(preS / ds.bin_size)): ...
        min(numel(rows), firstRow + round(postS / ds.bin_size));
    viewRows = rows(viewLocal);
    timeS = ds.time(viewRows) - eventTime;

    [clusterIds, eventIndex, expectedLag, expectedZ] = ...
        local_anticipatory(results, firstChannels);
    spikes = cell(numel(clusterIds), 1);
    for n = 1:numel(clusterIds)
        source = keptSpikes{results.cluster_ids == clusterIds(n)} - eventTime;
        spikes{n} = source(source >= timeS(1) & source <= timeS(end));
    end

    eventView = ds.event_matrix(viewRows, eventCols);
    onset = struct('trial', map.trial, 'segment_id', find([ds.segment_map.trial] == map.trial & ...
        [ds.segment_map.row_start] == map.row_start, 1), ...
        'first_event_names', {results.events(firstChannels)}, ...
        'quiet_before_s', size(pre, 2) * ds.bin_size, ...
        'quiet_to_event_gap_s', (firstRow - pre(end) - 1) * ds.bin_size, ...
        'quiet_interval_s', [ds.time(rows(pre(1))) - eventTime, ...
            ds.time(rows(pre(end))) - eventTime + ds.bin_size], ...
        'time_s', timeS(:), ...
        'right_foot_x', local_relative_foot(ds.signal_matrix(viewRows, signalCols(4)), ...
            ds.signal_matrix(viewRows, signalCols(1))), ...
        'left_foot_x', local_relative_foot(ds.signal_matrix(viewRows, signalCols(5)), ...
            ds.signal_matrix(viewRows, signalCols(1))), ...
        'body_speed', speed(viewLocal), ...
        'event_matrix', eventView, 'event_names', {results.events}, ...
        'cluster_ids', clusterIds, 'anticipatory_event_index', eventIndex, ...
        'expected_lag_ms', expectedLag, 'expected_peak_z', expectedZ, ...
        'spikes_relative_s', {spikes});
end

%% LOCAL_RELATIVE_FOOT A foot trace relative to the body, zeroed at the view's start.
function x = local_relative_foot(foot, body)
    x = -(foot - body);
    x = x - x(1);
end

%% LOCAL_ANTICIPATORY Each neuron's best pre-zero significant PSTH peak, if any.
function [clusterIds, eventIndex, lagMs, peakZ] = local_anticipatory(results, channels)
    clusterIds = zeros(0, 1); eventIndex = zeros(0, 1);
    lagMs = zeros(0, 1); peakZ = zeros(0, 1);
    if ~results.null.computed; return; end
    for n = 1:numel(results.cluster_ids)
        bestZ = -Inf; bestEvent = NaN; bestLag = NaN;
        for e = channels(:)'
            profile = squeeze(results.psth_null_z(n, e, :));
            [~, k] = max(abs(profile), [], 'omitnan');
            if isempty(k) || ~isfinite(profile(k)); continue; end
            if isfield(results, 'significant')
                significant = results.significant(n, e);
            else
                significant = results.null.p_value_fwer(n, e) < results.null.alpha;
            end
            if significant && results.time_ms(k) < 0 && profile(k) > 0 && profile(k) > bestZ
                bestZ = profile(k); bestEvent = e; bestLag = results.time_ms(k);
            end
        end
        if isfinite(bestEvent)
            clusterIds(end+1, 1) = results.cluster_ids(n); %#ok<AGROW>
            eventIndex(end+1, 1) = bestEvent; %#ok<AGROW>
            lagMs(end+1, 1) = bestLag; %#ok<AGROW>
            peakZ(end+1, 1) = bestZ; %#ok<AGROW>
        end
    end
end

%% LOCAL_RUNS Start/stop row pairs of every contiguous true run in a mask.
function runs = local_runs(mask)
    starts = find(diff([false; mask(:)]) == 1);
    stops = find(diff([mask(:); false]) == -1);
    runs = [starts, stops];
end

%% LOCAL_PRE_RUN The nearest qualifying quiet run ending before eventRow.
function run = local_pre_run(runs, eventRow, minBins, maxGapBins)
    eligible = runs(runs(:, 2) < eventRow & ...
        (runs(:, 2) - runs(:, 1) + 1) >= minBins & ...
        (eventRow - runs(:, 2) - 1) <= maxGapBins, :);
    if isempty(eligible); run = []; else; run = eligible(end, 1):eligible(end, 2); end
end

%% LOCAL_POST_RUN The nearest qualifying quiet run starting after eventRow.
function run = local_post_run(runs, eventRow, minBins, maxGapBins)
    eligible = runs(runs(:, 1) > eventRow & ...
        (runs(:, 2) - runs(:, 1) + 1) >= minBins & ...
        (runs(:, 1) - eventRow - 1) <= maxGapBins, :);
    if isempty(eligible); run = []; else; run = eligible(1, 1):eligible(1, 2); end
end

%% LOCAL_EMPTY_ONSET A 0x0 onset-record struct array of the right schema.
function s = local_empty_onset()
    s = struct('trial', {}, 'segment_id', {}, 'first_event_names', {}, ...
        'quiet_before_s', {}, 'quiet_to_event_gap_s', {}, 'quiet_interval_s', {}, ...
        'time_s', {}, ...
        'right_foot_x', {}, 'left_foot_x', {}, 'body_speed', {}, ...
        'event_matrix', {}, 'event_names', {}, 'cluster_ids', {}, ...
        'anticipatory_event_index', {}, 'expected_lag_ms', {}, ...
        'expected_peak_z', {}, 'spikes_relative_s', {});
end

%% LOCAL_EMPTY_OFFSET A 0x0 offset-record struct array of the right schema.
function s = local_empty_offset()
    s = struct('trial', {}, 'segment_id', {}, 'last_event_names', {}, ...
        'quiet_after_s', {}, 'event_to_quiet_gap_s', {});
end
