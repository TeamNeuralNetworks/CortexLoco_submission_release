%% CSP_BUILD_DATASET Build the canonical Dataset artifact for one recording x condition.
%
%   ds = csp_build_dataset('m0023_s01_runway')
%   ds = csp_build_dataset('m0023_s01', 'condition', 'runway')
%   ds = csp_build_dataset('m0023_s01_runway', 'rebuild', true)
%   ds = csp_build_dataset('m0023_s01_runway', 'params', csp_params_dataset('spike_count_bin_size', 0.02))
%
% This is the ONE crossing from source/ to the analysis layers. It reads the
% read-only source subset, aligns spikes and behaviour onto a single time base,
% and writes one canonical extracted Dataset artifact:
%
%   <output_root>/data/datasets/<dataset_id>/dataset.mat
%
% Analyses take a Dataset and their own parameters, and nothing else. They never
% resolve a raw path, so trial selection and TTL alignment can only be wrong in
% one place.
%
% OPTIONS
%   'condition'  required only when datasetRef is a bare recording_id and the
%                recording has more than one condition
%   'params'     csp_params_dataset() struct; defaults to csp_params_dataset().
%                Only the canonical default Dataset contract is persisted.
%                Non-default params are allowed for ad-hoc builds only when
%                save=false.
%   'rebuild'    true to ignore an existing artifact (default false)
%   'save'       false to compute without writing (default true)
%
% MISSING TRIALS
% Seven mocap trials were not present when source/ was copied. Each is declared
% in the registry as trials_known_missing. This builder ERRORS on any trial that
% is absent without being declared, so that losing a file can never silently
% shrink the analysed set. Both the requested and the actually-used trials are
% recorded on the artifact.
%
% Author: Charlotte Bichara

function ds = csp_build_dataset(datasetRef, varargin)
    opts = local_parse(varargin{:});

    %% resolve the dataset and its cache path
    d = csp_resolve_recording(datasetRef, opts.condition);
    params = opts.params;
    canonicalParams = csp_params_dataset();
    paramsId = csp_params_id(params, 'dataset');
    canonicalParamsId = csp_params_id(canonicalParams, 'dataset');
    paramsAreCanonical = isequaln(params, canonicalParams);

    p = csp_paths();
    outPath = fullfile(p.datasetsRoot, d.dataset_id, 'dataset.mat');

    if opts.save && ~paramsAreCanonical
        error('csp_build_dataset:nonCanonicalSave', ...
            ['Only the canonical Dataset contract is persisted at\n  %s\n' ...
             'Requested params_id %s differs from the canonical %s. ' ...
             'Pass save=false for an ad-hoc build, or use csp_params_dataset() unchanged.'], ...
            outPath, paramsId, canonicalParamsId);
    end

    %% return the cached artifact unless a rebuild was requested
    if paramsAreCanonical && ~opts.rebuild && isfile(outPath)
        ds = csp_load_artifact(outPath, 'csp.dataset/3');
        if local_is_current_canonical_cache(ds, canonicalParamsId)
            fprintf('csp_build_dataset: loaded cached %s (%s).\n', d.dataset_id, canonicalParamsId);
            return
        end
        fprintf(['csp_build_dataset: cached %s is missing canonical legacy metadata ' ...
                 'or was built from a retired Dataset contract; rebuilding.\n'], d.dataset_id);
    end

    if paramsAreCanonical
        fprintf('csp_build_dataset: building %s (%s)...\n', d.dataset_id, paramsId);
    else
        fprintf('csp_build_dataset: building %s (%s, ad hoc unsaved)...\n', d.dataset_id, paramsId);
    end
    buildTimer = tic;

    %% read spikes, build the synthetic behaviour time base, then align spikes onto it
    ks = csp_read_sorted_spikes(d.recording_id, 'good');
    beh = local_build_behaviour(d, params, ks);
    spikes = local_align_spikes(ks, beh.segment_map);

    %% assemble the Dataset artifact
    ds = struct();
    ds.schema      = 'csp.dataset/3';

    % --- Identity -------------------------------------------------------------
    ds.dataset_id   = d.dataset_id;
    ds.recording_id = d.recording_id;
    ds.condition    = d.condition;
    ds.mouse_id     = d.row.mouse_id{1};
    ds.session_id   = d.row.session_id{1};

    % --- Time base ------------------------------------------------------------
    ds.time              = beh.edges(:);
    ds.sr                = beh.sr;
    ds.bin_size          = beh.bin_size;
    ds.validTimeSegments = beh.validTimeSegments;
    ds.segment_map       = beh.segment_map;
    ds.segment_id        = beh.segment_id;
    ds.trial_id          = beh.trial_id;
    ds.ephys_segment_id  = beh.ephys_segment_id;
    ds.ephys_trial_id    = beh.ephys_trial_id;
    ds.ephys_context_s   = [params.ephys_context_pre_s, params.ephys_context_post_s];

    % --- Behaviour ------------------------------------------------------------
    ds.signal_names  = beh.signal_names;
    ds.signal_matrix = beh.signal_matrix;
    ds.event_names   = beh.event_names;
    ds.event_matrix  = beh.event_matrix;
    ds.cleanup_v2_legacy = beh.cleanup_v2_legacy;

    % --- Spikes ---------------------------------------------------------------
    ds.cluster_ids       = ks.cluster_ids;
    ds.cluster_quality   = ks.cluster_quality;
    ds.cluster_selection = ks.cluster_selection;
    ds.spiketimes        = spikes.spiketimes;
    ds.spike_counts      = spikes.spike_counts;
    ds.spike_support_counts = spikes.spike_support_counts;

    % --- Trial accounting ----------------------------------------------------
    ds.trials_requested     = beh.trials_requested;
    ds.trials_used          = beh.trials_used;
    ds.trials_missing       = beh.trials_missing;
    ds.trials_no_steps      = beh.trials_no_steps;
    ds.ttl_trial_offset     = d.spec.ttl_trial_offset;

    % --- Provenance ----------------------------------------------------------
    inputFiles = [ks.source_files(:); beh.mocap_files(:)];
    ds.provenance = csp_provenance('inputs', inputFiles, 'params', params, ...
        'params_id', paramsId);

    fprintf(['csp_build_dataset: %s done in %.0fs -- %d segments, %d bins, ' ...
             '%d channels, %d clusters, %d/%d trials used.\n'], ...
        d.dataset_id, toc(buildTimer), size(ds.validTimeSegments, 1), ...
        numel(ds.time), numel(ds.signal_names), numel(ds.cluster_ids), ...
        numel(ds.trials_used), numel(ds.trials_requested));

    if opts.save
        csp_save_artifact(outPath, ds);
        fprintf('csp_build_dataset: wrote %s\n', outPath);
    end
end

%% LOCAL_IS_CURRENT_CANONICAL_CACHE True when a cached Dataset already satisfies the canonical contract.
function tf = local_is_current_canonical_cache(ds, canonicalParamsId)
    tf = isfield(ds, 'cleanup_v2_legacy') && isfield(ds, 'provenance') && ...
        isfield(ds.provenance, 'params_id') && strcmp(ds.provenance.params_id, canonicalParamsId);
end

%% LOCAL_PARSE Name/value options: 'condition', 'params', 'rebuild', 'save'.
function opts = local_parse(varargin)
    opts = struct('condition', '', 'params', [], 'rebuild', false, 'save', true);
    opts = csp_parse_options(opts, 'csp_build_dataset', varargin);
    if isempty(opts.params)
        opts.params = csp_params_dataset();
    end
end

%% LOCAL_BUILD_BEHAVIOUR Build behaviour cores separated by neural-only context.
%
% Each source segment becomes one independent synthetic block:
%
%   [ephys-only pre-context | observed behaviour | ephys-only post-context]
%
% Behaviour is NaN and events are zero in the context rows. The wider block is
% nevertheless tied to the original ephys clock through segment_map, allowing
% downstream analyses to filter and lag neural activity without borrowing from
% another source segment.
function beh = local_build_behaviour(d, params, ks)
    trials = d.spec.trials;
    knownMissing = d.spec.trials_known_missing;
    ttlOffset = d.spec.ttl_trial_offset;
    trialWindows = d.row.trial_windows{1};
    overrides = d.row.step_peak_overrides{1};

    fsMocap = params.fs_mocap;
    binSize = params.spike_count_bin_size;
    preBins = ceil(params.ephys_context_pre_s / binSize);
    postBins = ceil(params.ephys_context_post_s / binSize);

    %% accumulators built up one trial (and one NaN-free sub-interval) at a time
    mocapVarNames = {};
    validTimeSegments = [];
    signalMatrix = [];
    eventMatrix = zeros(0, 4);
    segmentId = zeros(0, 1);
    trialId = zeros(0, 1);
    ephysSegmentId = zeros(0, 1);
    ephysTrialId = zeros(0, 1);
    segmentMap = local_empty_segment_map();
    segmentCount = 0;
    legacyOffset = 0;
    legacyTimeEnd = NaN;
    legacyEventTimes = cell(1, 4);
    legacyStepFrames = cell(1, 4);
    legacyFirstStep = cell(1, 4);
    legacyStepTraces = struct('time', {}, 'x', {}, 'y', {}, 'z', {}, ...
        'start_time', {}, 'stop_time', {});

    trialsUsed = [];
    trialsMissing = [];
    trialsNoSteps = [];
    mocapFiles = {};

    for trial = trials
        %% read this trial's mocap table, skipping declared-missing trials
        [mocapTable, info] = csp_read_mocap_trial(d.recording_id, trial);
        if ~info.found
            trialsMissing(end+1) = trial; %#ok<AGROW>
            if ~ismember(trial, knownMissing)
                error('csp_build_dataset:unexpectedMissingTrial', ...
                    ['%s trial %d is absent from source/ but is NOT declared in the ' ...
                     'registry as trials_known_missing.\n  expected: %s\n' ...
                     'Either restore the file or declare it in config/csp_recording_registry.m ' ...
                     'so the loss is explicit.'], ...
                    d.dataset_id, trial, info.path);
            end
            warning('csp_build_dataset:knownMissingTrial', ...
                '%s trial %d skipped (declared missing in the registry).', ...
                d.dataset_id, trial);
            continue
        end
        mocapFiles{end+1} = info.path; %#ok<AGROW>

        if isempty(mocapVarNames)
            isNum = varfun(@isnumeric, mocapTable, 'OutputFormat', 'uniform');
            allNames = mocapTable.Properties.VariableNames;
            mocapVarNames = allNames(isNum & ~strcmp(allNames, 'Var1'));
        end

        %% trial frame window: a registered window if declared, else the non-NaN span
        trialField = sprintf('t%d', trial);
        if isfield(trialWindows, trialField)
            TF = trialWindows.(trialField);
            frameWindow = [round(TF(1) * 200), round(TF(end) * 200)];
        else
            nonNan = find(~isnan(mocapTable.left_foot_z));
            frameWindow = [nonNan(1), nonNan(end)];
        end

        %% NaN-free sub-intervals within that window
        intervals = local_valid_intervals(mocapTable, frameWindow, params);

        %% TTL index for this trial, and the step-detection settings to use
        ttlIndex = trial - ttlOffset;
        if ttlIndex < 1 || ttlIndex > numel(ks.ttl_mocap_onsets_s)
            error('csp_build_dataset:ttlIndexOutOfRange', ...
                ['%s trial %d maps to TTL index %d, but only %d mocap onsets exist.\n' ...
                 'Check ttl_trial_offset for this condition in the registry.'], ...
                d.dataset_id, trial, ttlIndex, numel(ks.ttl_mocap_onsets_s));
        end
        trialOnset = ks.ttl_mocap_onsets_s(ttlIndex);

        stepPeak = local_step_peak(params, overrides, d.condition, trial);

        %% build one synthetic block per NaN-free sub-interval
        trialContributed = false;
        for sub = 1:size(intervals, 1)
            timeValues = intervals(sub, 1):intervals(sub, 2);

            seg = csp_segment_behaviour(mocapTable, timeValues, params, stepPeak);
            legacySeg = seg;
            if params.include_edge_steps
                legacyParams = params;
                legacyParams.include_edge_steps = false;
                legacySeg = csp_segment_behaviour(mocapTable, timeValues, legacyParams, stepPeak);
            end
            timeMocap = seg.time_mocap;
            idxSwing = seg.idx_swing; idxStance = seg.idx_stance;

            % Skip an interval with no complete swing/stance to anchor a segment.
            if isempty(idxSwing) || isempty(idxStance); continue; end

            windowMocap = [trialOnset + (timeValues(1) / fsMocap); ...
                           trialOnset + (timeValues(end) / fsMocap)];

            segmentCount = segmentCount + 1;
            trialContributed = true;

            %% bin this interval's raw mocap onto the fixed-size analysis grid
            rawSegment = mocapTable{timeValues, mocapVarNames};
            sourceTime = timeMocap - timeMocap(1);
            sourceDuration = windowMocap(2) - windowMocap(1);
            nCore = floor((sourceDuration + binSize * 1e-9) / binSize) + 1;
            coreTime = (0:nCore-1)' * binSize;
            nBlock = preBins + nCore + postBins;

            blockRowStart = size(signalMatrix, 1) + 1;
            coreRowStart = blockRowStart + preBins;
            coreRowStop = coreRowStart + nCore - 1;
            blockRowStop = blockRowStart + nBlock - 1;
            ephysOffset = (blockRowStart - 1) * binSize;
            segmentStart = (coreRowStart - 1) * binSize;
            segmentStop = (coreRowStop) * binSize;

            blockSignal = nan(nBlock, numel(mocapVarNames));
            for c = 1:numel(mocapVarNames)
                blockSignal(preBins + (1:nCore), c) = ...
                    local_bin_continuous(sourceTime, coreTime, rawSegment(:, c));
            end
            signalMatrix = [signalMatrix; blockSignal]; %#ok<AGROW>

            %% bin step-event onsets the same way, into the same core rows
            [onsetSeconds, ~, ~] = csp_segment_event_onsets(seg);
            [legacyOnsetSeconds, legacyStepFramesThis, legacyFirstStepThis, ...
                legacyStepRanges] = csp_segment_event_onsets(legacySeg);

            %% cut one right-limb foot trace per step, on the legacy time axis
            % same order as event_times{1}; time is relative to the segment start
            % plus the running legacy offset, exactly like the event times
            legacyTime = legacySeg.time_mocap(:) - legacySeg.time_mocap(1) + legacyOffset;
            for s = 1:size(legacyStepRanges, 1)
                rows = legacyStepRanges(s, 1):legacyStepRanges(s, 2);
                legacyStepTraces(end+1) = struct( ...
                    'time', legacyTime(rows), ...
                    'x', legacySeg.X_foot_R(rows), ...
                    'y', legacySeg.Y_foot_R(rows), ...
                    'z', legacySeg.Z_foot_R(rows), ...
                    'start_time', legacyTime(rows(1)), ...
                    'stop_time', legacyTime(rows(end))); %#ok<AGROW>
            end
            blockEvents = zeros(nBlock, 4);
            for e = 1:4
                blockEvents(preBins + (1:nCore), e) = ...
                    histcounts(onsetSeconds{e}, [coreTime; Inf])';
                legacyEventTimes{e} = [legacyEventTimes{e}; ...
                    legacyOnsetSeconds{e}(:) + legacyOffset]; %#ok<AGROW>
                legacyStepFrames{e} = [legacyStepFrames{e}; ...
                    legacyStepFramesThis{e}(:)]; %#ok<AGROW>
                legacyFirstStep{e} = [legacyFirstStep{e}; ...
                    logical(legacyFirstStepThis{e}(:))]; %#ok<AGROW>
            end
            eventMatrix = [eventMatrix; blockEvents]; %#ok<AGROW>

            %% extend the segment/trial id vectors: zero in context rows, real id in the core
            segmentId = [segmentId; zeros(preBins, 1); ...
                repmat(segmentCount, nCore, 1); zeros(postBins, 1)]; %#ok<AGROW>
            trialId = [trialId; zeros(preBins, 1); ...
                repmat(trial, nCore, 1); zeros(postBins, 1)]; %#ok<AGROW>
            ephysSegmentId = [ephysSegmentId; ...
                repmat(segmentCount, nBlock, 1)]; %#ok<AGROW>
            ephysTrialId = [ephysTrialId; repmat(trial, nBlock, 1)]; %#ok<AGROW>

            %% require the ephys recording to actually cover the requested context window
            physicalCoreStart = windowMocap(1);
            physicalBlockStart = physicalCoreStart - preBins * binSize;
            physicalBlockStop = physicalCoreStart + (nCore + postBins) * binSize;
            local_assert_ephys_support( ...
                physicalBlockStart, physicalBlockStop, ks, trial, segmentCount);

            segmentMap(end+1) = struct( ...
                'trial', trial, ...
                'ttl_index', ttlIndex, ...
                'window', windowMocap(:)', ...
                'source_duration', sourceDuration, ...
                'offset', segmentStart, ...
                'duration', nCore * binSize, ...
                'row_start', coreRowStart, ...
                'row_stop', coreRowStop, ...
                'n_rows', nCore, ...
                'ephys_window', [physicalBlockStart, physicalBlockStop], ...
                'ephys_offset', ephysOffset, ...
                'ephys_duration', nBlock * binSize, ...
                'ephys_row_start', blockRowStart, ...
                'ephys_row_stop', blockRowStop, ...
                'ephys_n_rows', nBlock, ...
                'pre_context_s', preBins * binSize, ...
                'post_context_s', postBins * binSize); %#ok<AGROW>
            validTimeSegments(end+1, :) = [segmentStart, segmentStop]; %#ok<AGROW>
            legacyOffset = legacyOffset + sourceDuration;
            mocapDuration = timeMocap(end) - timeMocap(1);
            if isnan(legacyTimeEnd)
                legacyTimeEnd = mocapDuration;
            else
                legacyTimeEnd = legacyTimeEnd + timeMocap(end) - ...
                    timeMocap(1) + 1 / fsMocap;
            end
        end

        if trialContributed
            trialsUsed(end+1) = trial; %#ok<AGROW>
        else
            trialsNoSteps(end+1) = trial; %#ok<AGROW>
        end
    end

    if isempty(segmentMap)
        error('csp_build_dataset:noData', ...
            'No valid behaviour segments for %s.', d.dataset_id);
    end

    %% assemble the behaviour struct handed back to csp_build_dataset
    time = (0:size(signalMatrix, 1)-1)' * binSize;

    beh = struct();
    beh.signal_names      = mocapVarNames;
    beh.signal_matrix     = signalMatrix;
    beh.event_names       = {'R swing', 'R stance', 'L swing', 'L stance'};
    beh.event_matrix      = eventMatrix;
    beh.validTimeSegments = validTimeSegments;
    beh.segment_map       = segmentMap;
    beh.segment_id        = segmentId;
    beh.trial_id          = trialId;
    beh.ephys_segment_id  = ephysSegmentId;
    beh.ephys_trial_id    = ephysTrialId;
    beh.edges             = time;
    beh.sr                = 1 / binSize;
    beh.bin_size          = binSize;
    beh.trials_requested  = trials;
    beh.trials_used       = trialsUsed;
    beh.trials_missing    = trialsMissing;
    beh.trials_no_steps   = trialsNoSteps;
    beh.mocap_files       = mocapFiles;
    % event_times/step_frames/first_step are all in detection (time) order, one
    % entry per paired step. cleanup_v2's PSTH sorts these by step_frames before
    % aligning while its reliability analysis keeps them in this order, so both
    % orderings have to stay recoverable from the artifact rather than being
    % baked in here.
    beh.cleanup_v2_legacy = struct( ...
        'event_times', {legacyEventTimes}, ...
        'step_frames', {legacyStepFrames}, ...
        'first_step', {legacyFirstStep}, ...
        'step_traces', legacyStepTraces, ...
        'valid_time_segments', local_legacy_segments(segmentMap), ...
        'time_end', legacyTimeEnd);
end

%% LOCAL_LEGACY_SEGMENTS Concatenate closed-step segments on the legacy time axis.
function segments = local_legacy_segments(segmentMap)
    segments = zeros(numel(segmentMap), 2);
    offset = 0;
    for i = 1:numel(segmentMap)
        segments(i, :) = [offset, offset + segmentMap(i).source_duration];
        offset = segments(i, 2);
    end
end

%% LOCAL_EMPTY_SEGMENT_MAP Stable schema for behaviour and neural support bounds.
function map = local_empty_segment_map()
    map = struct( ...
        'trial', {}, 'ttl_index', {}, 'window', {}, 'source_duration', {}, ...
        'offset', {}, 'duration', {}, ...
        'row_start', {}, 'row_stop', {}, 'n_rows', {}, ...
        'ephys_window', {}, 'ephys_offset', {}, 'ephys_duration', {}, ...
        'ephys_row_start', {}, 'ephys_row_stop', {}, 'ephys_n_rows', {}, ...
        'pre_context_s', {}, 'post_context_s', {});
end

%% LOCAL_ASSERT_EPHYS_SUPPORT Fail rather than silently truncate neural context.
function local_assert_ephys_support(startTime, stopTime, ks, trial, segment)
    observedStart = min(ks.spike_times);
    observedStop = max(ks.spike_times);
    if startTime < 0 || stopTime > observedStop
        error('csp_build_dataset:insufficientEphysSupport', ...
            ['Trial %d segment %d requests ephys %.3f--%.3f s, outside the ' ...
             'recording support inferred from sorted spikes (0--%.3f s).'], ...
            trial, segment, startTime, stopTime, observedStop);
    end
    if observedStart > startTime
        warning('csp_build_dataset:noEarlySpikes', ...
            ['No sorted spike precedes requested context start %.3f s ' ...
             '(first spike %.3f s). Context is retained but cannot prove signal ' ...
             'availability from spike silence alone.'], startTime, observedStart);
    end
end

%% LOCAL_VALID_INTERVALS Split a trial window into NaN-free usable intervals.
function intervals = local_valid_intervals(mocapTable, frameWindow, params)
    rawL    = mocapTable.left_foot_z(frameWindow(1):frameWindow(2));
    rawR    = mocapTable.right_foot_z(frameWindow(1):frameWindow(2));
    rawBack = mocapTable.back1_x(frameWindow(1):frameWindow(2));

    % A gap counts only once it runs at least min_nan_frames -- shorter NaN
    % runs are left inside their interval rather than splitting it needlessly.
    nanMask = isnan(rawL) | isnan(rawR) | isnan(rawBack);
    nanStarts = strfind([0, nanMask'], [0 1]);
    nanEnds   = strfind([nanMask', 0], [1 0]);
    longNan = (nanEnds - nanStarts + 1) >= params.min_nan_frames;
    nanStarts = nanStarts(longNan);
    nanEnds   = nanEnds(longNan);

    starts = frameWindow(1);
    ends   = [];
    for k = 1:numel(nanStarts)
        ends(end+1)   = frameWindow(1) + nanStarts(k) - 2; %#ok<AGROW>
        starts(end+1) = frameWindow(1) + nanEnds(k);       %#ok<AGROW>
    end
    ends(end+1) = frameWindow(2);

    % Drop any interval too short to be usable.
    keep = (ends - starts) >= params.min_interval_frames;
    intervals = [starts(keep)', ends(keep)'];
end

%% LOCAL_STEP_PEAK Registry override for this trial, else the default.
function stepPeak = local_step_peak(params, overrides, condition, trial)
    stepPeak = struct('prominence', params.step_peak_prominence, ...
                      'min_distance', params.step_peak_min_distance);
    for i = 1:numel(overrides)
        o = overrides(i);
        if strcmpi(o.condition, condition) && o.trial == trial
            stepPeak.prominence = o.prominence;
            stepPeak.min_distance = o.min_distance;
            return
        end
    end
end

%% LOCAL_BIN_CONTINUOUS Bin one raw channel onto the fixed analysis time grid.
function yBinned = local_bin_continuous(timeVec, edges, yRaw)
    binIdx = discretize(timeVec(:), [edges(:); Inf]);
    nBins = numel(edges);
    yBinned = NaN(nBins, 1);
    valid = isfinite(binIdx) & isfinite(yRaw(:));
    if any(valid)
        yBinned = accumarray(binIdx(valid), yRaw(valid), [nBins, 1], @mean, NaN);
    end
    % Fill any still-empty bins by interpolating/extrapolating from the ones
    % that did get a value, so a sparse source signal still yields a full column.
    missing = ~isfinite(yBinned);
    if any(missing)
        good = find(isfinite(yBinned));
        if isscalar(good)
            yBinned(missing) = yBinned(good);
        elseif numel(good) >= 2
            yBinned(missing) = interp1(good, yBinned(good), find(missing), 'linear', 'extrap');
        else
            yBinned(:) = 0;
        end
    end
end

%% LOCAL_ALIGN_SPIKES Map neural support windows onto the synthetic time base.
%
% SPIKETIMES includes the ephys-only context around every behaviour segment.
% SPIKE_COUNTS remains the count inside observed behaviour cores and therefore
% keeps neuron-inclusion thresholds independent of the configured context.
function spikes = local_align_spikes(ks, segmentMap)
    nClusters = numel(ks.cluster_ids);
    spiketimes = cell(nClusters, 1);
    spikeCounts = zeros(nClusters, 1);
    spikeSupportCounts = zeros(nClusters, 1);

    for ci = 1:nClusters
        allTimes = ks.spike_times(ks.spike_clusters == ks.cluster_ids(ci));
        aligned = [];
        coreCount = 0;
        for si = 1:numel(segmentMap)
            support = segmentMap(si).ephys_window;
            inSupport = allTimes(allTimes >= support(1) & allTimes < support(2));
            aligned = [aligned; ...
                inSupport - support(1) + segmentMap(si).ephys_offset]; %#ok<AGROW>

            coreStart = segmentMap(si).window(1);
            coreStop = coreStart + segmentMap(si).duration;
            coreCount = coreCount + nnz(allTimes >= coreStart & allTimes < coreStop);
        end
        spiketimes{ci} = sort(aligned);
        spikeCounts(ci) = coreCount;
        spikeSupportCounts(ci) = numel(aligned);
    end

    spikes = struct('spiketimes', {spiketimes}, ...
        'spike_counts', spikeCounts, ...
        'spike_support_counts', spikeSupportCounts);
end
