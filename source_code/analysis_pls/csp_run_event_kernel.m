%% CSP_RUN_EVENT_KERNEL Event-kernel encoding model for one dataset. Computes. Draws only when asked.
%
%   results = csp_run_event_kernel('m0023_s01_runway')
%   results = csp_run_event_kernel(id, 'params', csp_params_event_kernel('n_shuffle', 0))
%   [results, longTable] = csp_run_event_kernel(id, 'save', false)
%   % one window per neuron, placed from that dataset's onset PLS results:
%   results = csp_run_event_kernel(id, 'positioning_pls', plsResults, ...
%       'params', csp_params_event_kernel('window_mode', 'positioned'))
%   % ...or placed from its onset PSTH peaks instead, via window_source:
%   results = csp_run_event_kernel(id, 'positioning_psth', psthResults, ...
%       'params', csp_params_event_kernel('window_mode', 'positioned', 'window_source', 'psth'))
%
% Answers the question the PLS cannot: not "which channel does this neuron
% correlate with", but "which channel explains something about this neuron that
% NO OTHER channel explains".
%
% THE MODEL
%   rate_n(t) = c + sum_b sum_tau k_nb(tau) * event_b(t - tau)
%
% All of params.behaviour_spec's channels enter one fit (the four step onsets
% by default; a continuous behaviour_spec such as kinematics joint angles
% works the same way -- see csp_event_kernel_design.m), each with its own
% kernel over params.kernel_range_ms (+/-150 ms by default, capped at one
% gait cycle wide -- see csp_params_event_kernel.m). The gait's fixed event
% order -- the reason a neuron locked to R swing also correlates with the
% other three at shifted lags -- is therefore accounted for INSIDE the model,
% by letting the channels compete, rather than being subtracted out of the
% regressor beforehand.
%
% WHY IT IS A PARTITION AND NOT A PREPROCESSING STEP
% Collinearity between the four channels is a property of the PREDICTORS, so it
% is handled among them. Editing the target instead -- subtracting from each
% channel what the others predict of it -- changes what the regressor means:
% every step no longer counts equally, and the fit starts asking whether firing
% tracks the size of a step's leftover rather than whether the neuron responds
% to the event. Here every step contributes with equal weight, the kernel keeps
% its sign and shape, and the arbitration between channels falls out as a
% variance partition. csp_demo_synthetic_encoding checks all of this against a
% simulation whose answers are known in advance.
%
% WHAT THIS MODEL ASSUMES, AND WHEN THE ASSUMPTION FAILS
% A kernel in absolute time assumes a FIXED LATENCY from event to response. A
% neuron locked to cycle PHASE has no fixed latency -- its delay stretches with
% cycle duration -- so the model is misspecified for it and returns a large
% shared term. That is the right conclusion (no channel is its answer) reached
% for the wrong reason, so keep the two cases apart: csp_run_phase_dtw flags the
% neurons locked to the DTW-warped step phase. Read a channel attribution with
% that flag in mind, and with the spread of cycle durations (cycle_duration_cv).
%
% WHERE EACH NEURON'S WINDOW SITS
% The window may be no wider than one step cycle, but responses sit well before
% the events, so a window centred on the event can exclude the peak of the
% channel that should explain a neuron -- and the fit then hands that firing to
% whichever other channel has an event at a lag the window does contain.
% params.window_mode = 'positioned' keeps the span but places each neuron's
% window from its own onset peaks, so that the two highest-ranked channels both
% lie inside it (csp_event_kernel_positions). params.window_source picks which
% analysis supplies those peaks: the onset PLS lag scan (default) or the onset
% PSTH's own peak-z lag per event. Whichever it is must report the very
% channels this model fits (a kinematics kernel is placed from a kinematics
% PLS, never from an onset one); a mismatch is an error, not a silent
% placement. When the two peaks are too far apart to
% share a window, the runner-up may be read one cycle nearer, since a lag and
% the same lag a cycle away are equally valid readings of a periodic response
% (params.positioned_alias_fold).
%
% HOW WIDE THAT WINDOW IS
% params.kernel_range_ms is a REQUEST. Each recording's own step period is
% measured before anything is positioned, and csp_event_kernel_span caps the span
% strictly below it, so a short-cycle recording is fitted at a narrower window
% rather than an aliased one. The cap only narrows -- a long cycle is not allowed
% to widen it, because span would then track task and confound every between-task
% comparison of channel attribution. Positioning and fitting share the capped
% span, and results.kernel_span_ms records what was actually used.
%
% Neurons sharing a window are fitted together: each window group gets its own
% design, trial-grouped folds and surrogate fits. The surrogate scores are then
% pooled across groups before the max-statistic correction, so the family is
% still the whole recording, as in a fixed run. Every group rotates the same
% events with the same seed, so surrogate s is the same rotation in every group
% and pooling it is coherent. 'fixed' is the one-group case of the same code.
%
% With several groups, kernels are stored on the union of every group's taps
% (NaN outside a neuron's own window), and the row-level fields -- observed and
% predicted rate, channel contributions -- on the union of every group's rows
% (NaN where a neuron's group did not use the row).
%
% WHAT COMES BACK
%   ev_full     N x 1  held-out R2 with all channels: coupled to the cycle?
%   ev_single   N x B  held-out R2 of each channel alone: the gross association,
%                      inflated by the shared rhythm just as a raw PLS EV is
%   unique_ev   N x B  ev_full minus the model without that channel
%   shared_ev   N x 1  what the channels only explain jointly and none owns
%   kernels     N x B x L  the fitted response to each event (for a continuous
%                      channel: per SD of that channel, see channel_scale)
%   channel_is_event     1 x B  true for an onset impulse channel, false for a
%                        continuous one (z-scored before the fit)
%   channel_offset       1 x B  mean removed from each continuous channel (0 for events)
%   channel_scale        1 x B  SD each continuous channel was divided by (1 for events)
%   event_impulses       rows x B  the predictor channels as fitted: 0/1 onset
%                        trains, z-scored continuous channels
%   window_mode          'fixed' or 'positioned'
%   window_centre_ms     N x 1  centre of each neuron's window
%   window_contains_top2 N x 1  1/0: did the window hold the neuron's two leading
%                        PLS peaks (positioned); NaN when not asked (fixed)
%   window_positions     csp_event_kernel_positions table (positioned), else empty
%   window_groups        one element per window: centre_ms, range_ms,
%                        cluster_ids, n_analysis_rows
%
% A neuron whose shared_ev dominates its unique_ev is not a failed fit. It is
% the statement that at this gait regularity the four channels are not
% separable for that neuron -- a statement the lag scan has no way to make.
%
% OPTIONS
%   'params'           csp_params_event_kernel() struct
%   'dataset_params'   csp_params_dataset() struct
%   'positioning_pls'  csp_run_pls() results for this same dataset; required
%                      when params.window_mode is 'positioned' and
%                      params.window_source is 'pls' (the default)
%   'positioning_psth' csp_run_psth() results for this same dataset; required
%                      when params.window_mode is 'positioned' and
%                      params.window_source is 'psth'
%   'save'             write the artifact (default true)
%   'render'           draw this analysis's figures via csp_show (default false)
%
% Author: Antoine Valera

function [results, longTable] = csp_run_event_kernel(datasetRef, varargin)
    opts = local_parse(varargin{:});
    params = opts.params;

    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);
    fprintf('csp_run_event_kernel: %s\n', ds.dataset_id);
    runTimer = tic;

    %% decide each neuron's window: one group (fixed) or one per distinct centre
    [groups, clusterIds, positions] = local_window_groups(ds, params, ...
        opts.positioning_pls, opts.positioning_psth);

    %% fit every window group: design, trial-grouped folds, partition, surrogates
    fits = cell(numel(groups), 1);
    for g = 1:numel(groups)
        if numel(groups) > 1
            fprintf('csp_run_event_kernel: window %d/%d centred at %+g ms, %d neuron(s)\n', ...
                g, numel(groups), groups(g).centre_ms, numel(groups(g).cluster_ids));
        end
        fits{g} = local_fit_group(ds, params, groups(g));
    end

    %% merge the groups back into one neuron-ordered result
    merged = local_merge(fits, clusterIds, params);
    first = fits{1};

    %% assemble the results struct
    [N, B] = size(merged.unique_ev);
    results = struct();
    results.schema       = csp_results_schema('event_kernel');
    results.dataset_id   = ds.dataset_id;
    results.recording_id = ds.recording_id;
    results.condition    = ds.condition;
    results.mouse_id     = ds.mouse_id;
    results.session_id   = ds.session_id;

    results.cluster_ids  = merged.cluster_ids;
    results.spike_counts = merged.spike_counts;
    results.behaviours   = first.design.behaviours;
    results.taps_ms      = merged.taps_ms;
    % Carried into the artifact because it is what makes a kernel latency
    % readable: anything reported outside +/- half this period is one member of an
    % alias family, not a measurement. Every group has the same span, so the
    % first group's values describe all of them.
    results.cycle_period_ms = first.design.cycle_period_ms;
    results.kernel_span_ms  = first.design.kernel_span_ms;

    results.ev_full    = merged.ev_full;
    results.ev_single  = merged.ev_single;
    results.ev_drop    = merged.ev_drop;
    results.unique_ev  = merged.unique_ev;
    results.shared_ev  = merged.shared_ev;
    results.kernels    = merged.kernels;

    % Fraction of the neuron's explainable variance that any one channel owns.
    % Undefined when the full model explains nothing, so it stays NaN there
    % rather than dividing by a number indistinguishable from zero.
    denominator = merged.ev_full;
    denominator(denominator <= 0) = NaN;
    results.unique_fraction = merged.unique_ev ./ denominator;
    results.shared_fraction = merged.shared_ev ./ denominator;

    [~, preferred] = max(merged.unique_ev, [], 2, 'omitnan');
    results.preferred = preferred;
    results.peak_tap_ms = local_peak_taps(merged.kernels, merged.taps_ms);

    % Kept so the time-domain figure can show a genuinely held-out prediction
    % beside the observed rate instead of an in-sample one. The trial mean the
    % fit partialled out is added back to both, so the panel shows rates on their
    % real axis rather than a residual the reader would have to reinterpret.
    results.analysis_rows  = merged.rows;
    results.analysis_time  = ds.time(merged.rows);
    results.observed_rate  = merged.observed_rate;
    results.predicted_rate = merged.predicted_rate;
    results.trial_mean_rate = merged.trial_mean_rate;
    results.event_impulses = first.design.events(merged.rows, :);
    % How each channel entered the fit: an onset train as-is, or a continuous
    % channel z-scored, so a figure knows which it is drawing and a kernel of a
    % continuous channel can be read back in the channel's own units.
    results.channel_is_event = first.design.channel_is_event;
    results.channel_offset   = first.design.channel_offset;
    results.channel_scale    = first.design.channel_scale;
    % Each channel's own share of the fitted rate, rows x neurons x channels.
    % Stored rather than recomputed so the time-domain figure stays a pure reader
    % of the artifact: nothing it draws requires the design matrix to still exist.
    results.channel_contribution = merged.channel_contribution;

    results.lambda_index = merged.lambda_index;
    results.lambda_grid  = first.fit.lambda_grid;
    results.boundaries   = merged.boundaries;
    results.null         = merged.null;

    %% where each neuron's window sat
    results.window_mode = params.window_mode;
    groupCentres = [groups.centre_ms];
    results.window_centre_ms = groupCentres(merged.window_of)';
    results.window_contains_top2 = nan(N, 1);
    if ~isempty(positions)
        [~, at] = ismember(merged.cluster_ids(:), positions.cluster_id);
        results.window_contains_top2 = double(positions.contains_top2(at));
    end
    results.window_positions = positions;
    results.window_groups = struct('centre_ms', {groups.centre_ms}, 'range_ms', {groups.range_ms}, ...
        'cluster_ids', cellfun(@(f) f.design.cluster_ids, fits', 'UniformOutput', false), ...
        'n_analysis_rows', cellfun(@(f) numel(f.rows), fits', 'UniformOutput', false));

    results.provenance = csp_provenance( ...
        'inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'event_kernel'));
    results.provenance.dataset_id = ds.dataset_id;
    results.provenance.dataset_provenance = ds.provenance;
    if strcmp(params.window_mode, 'positioned')
        % Which source placed the windows, so a positioned result can be traced
        % back to it. Only the source actually used is stamped -- window_source
        % never reads the other one, so recording its identity too would imply a
        % provenance link that does not exist.
        results.provenance.window_source = params.window_source;
        if strcmp(params.window_source, 'pls')
            results.provenance.positioning_pls = local_source_identity(opts.positioning_pls);
        else
            results.provenance.positioning_psth = local_source_identity(opts.positioning_psth);
        end
    end

    longTable = csp_event_kernel_long_table(results);

    fprintf(['csp_run_event_kernel: %s done in %.1fs -- %d neurons x %d channels ' ...
             'x %d taps, %d window(s)\n  median full R2 = %.3f, median shared fraction = %.2f\n'], ...
        ds.dataset_id, toc(runTimer), N, B, numel(merged.taps_ms), numel(groups), ...
        median(merged.ev_full, 'omitnan'), ...
        median(results.shared_fraction, 'omitnan'));

    if opts.save
        csp_write_results('event_kernel', results, longTable);
    end

    if opts.render
        csp_show(results);
    end
end

%% LOCAL_PARSE Name/value options: 'params', 'dataset_params', 'positioning_pls', 'positioning_psth', 'save', 'render'.
function opts = local_parse(varargin)
    opts = csp_parse_options( ...
        struct('params', [], 'dataset_params', [], 'positioning_pls', [], 'positioning_psth', [], ...
            'save', true, 'render', false), ...
        'csp_run_event_kernel', varargin);
    if isempty(opts.params);         opts.params = csp_params_event_kernel();   end
    if isempty(opts.dataset_params); opts.dataset_params = csp_params_dataset(); end
end

%% LOCAL_WINDOW_GROUPS One window for every neuron (fixed), or one per distinct positioned centre.
%
% The SPAN is decided here, once, before anything is positioned or fitted, and
% every group then shares it. That ordering matters: if positioning assumed one
% span and the fit used another, a neuron could be placed on the promise of a
% window wider than the one it is actually fitted with, and its two leading peaks
% would no longer both be inside it.
function [groups, clusterIds, positions] = local_window_groups(ds, params, pls, psth)
    positions = table();
    if ~ismember(params.window_mode, {'fixed', 'positioned'})
        error('csp_run_event_kernel:unknownWindowMode', ...
            'Unknown window_mode ''%s''; use ''fixed'' or ''positioned''.', params.window_mode);
    end
    positioned = strcmp(params.window_mode, 'positioned');

    %% positioned: the chosen source must describe this recording
    % Checked before the design is built, so a mismatched call fails immediately
    % rather than after the expensive part. window_source picks which of the two
    % possible sources is actually required here; the other is simply unused.
    peakSource = [];
    if positioned
        windowSource = validatestring(params.window_source, {'pls', 'psth'}, ...
            'csp_run_event_kernel', 'window_source');
        switch windowSource
            case 'pls'
                if isempty(pls)
                    error('csp_run_event_kernel:noPositioningPls', ...
                        ['window_mode ''positioned'' with window_source ''pls'' needs this ' ...
                         'dataset''s onset PLS results: pass ''positioning_pls'', csp_run_pls() ' ...
                         'output for %s.'], ds.dataset_id);
                end
                if ~strcmp(pls.dataset_id, ds.dataset_id)
                    error('csp_run_event_kernel:positioningMismatch', ...
                        'positioning_pls describes %s, not %s.', pls.dataset_id, ds.dataset_id);
                end
            case 'psth'
                if isempty(psth)
                    error('csp_run_event_kernel:noPositioningPsth', ...
                        ['window_mode ''positioned'' with window_source ''psth'' needs this ' ...
                         'dataset''s onset PSTH results: pass ''positioning_psth'', csp_run_psth() ' ...
                         'output for %s.'], ds.dataset_id);
                end
                if ~strcmp(psth.dataset_id, ds.dataset_id)
                    error('csp_run_event_kernel:positioningMismatch', ...
                        'positioning_psth describes %s, not %s.', psth.dataset_id, ds.dataset_id);
                end
        end
        % Normalised once here, so csp_event_kernel_positions never has to know
        % which source it was given (see local_peak_source).
        peakSource = local_peak_source(windowSource, pls, psth);

        %% ...and must report the same channels this kernel fits
        % A window is placed from the peaks of two named channels; placing a
        % kinematics kernel from an onset PLS (or the reverse) would pick peaks
        % of channels that are not in the model at all. Resolving the spec here
        % is cheap, so the mismatch fails before any design is built.
        [~, kernelChannels] = csp_resolve_behaviour_spec(ds.signal_names, ds.signal_matrix, ...
            ds.event_names, ds.event_matrix, params.behaviour_spec, ds.sr);
        if ~isempty(setxor(cellstr(peakSource.behaviours), cellstr(kernelChannels)))
            error('csp_run_event_kernel:positioningChannelMismatch', ...
                ['The positioning %s for %s reports channels {%s}, but this kernel fits ' ...
                 '{%s}. Position from a %s run over the same behaviour_spec.'], ...
                upper(windowSource), ds.dataset_id, strjoin(cellstr(peakSource.behaviours), ', '), ...
                strjoin(cellstr(kernelChannels), ', '), upper(windowSource));
        end
    end

    %% this recording's own cycle, and the widest alias-free span it admits
    % The period is measured from the events, not from the window, so one design
    % at the requested range is enough to read it. That design's own alias
    % warning is suppressed here because capping the span is the fix for it --
    % warning about a window we are in the act of narrowing would be noise.
    previousWarning = warning('off', 'csp_event_kernel_design:aliasedKernel');
    restoreWarning = onCleanup(@() warning(previousWarning));
    reference = csp_event_kernel_design(ds, params);

    requestedSpan = diff(params.kernel_range_ms);
    spanMs = csp_event_kernel_span(requestedSpan, reference.cycle_period_ms, params.kernel_step_ms);
    half = spanMs / 2;
    centre = mean(params.kernel_range_ms);
    cappedParams = params;
    cappedParams.kernel_range_ms = centre + [-half, half];

    if spanMs < requestedSpan
        fprintf(['csp_run_event_kernel: %s has a %.0f ms step cycle, so the kernel span ' ...
                 'is capped from %g to %g ms to stay alias-free\n'], ...
            ds.dataset_id, reference.cycle_period_ms, requestedSpan, spanMs);
        % A narrower window crops fewer analysis rows, so it can keep neurons the
        % requested one dropped. The kept-neuron list has to come from the window
        % actually fitted, not from the one that was asked for.
        reference = csp_event_kernel_design(ds, cappedParams);
    end

    if ~positioned
        % Empty cluster_ids means "every neuron the design keeps"; the neuron
        % order is then the design's own. The centre is preserved and only the
        % span narrows, so an asymmetric fixed window stays where it was put.
        groups = struct('centre_ms', centre, 'range_ms', cappedParams.kernel_range_ms, ...
            'cluster_ids', []);
        clusterIds = [];
        return
    end

    %% the neurons the design keeps, then each one's window
    clusterIds = reference.cluster_ids;
    % The measured cycle lets a runner-up peak a whole cycle away be read one
    % cycle nearer when that is the only way both peaks fit (positioned_alias_fold).
    positions = csp_event_kernel_positions(clusterIds, peakSource, cappedParams, reference.cycle_period_ms);

    %% group neurons that share a centre
    centres = unique(positions.centre_ms)';
    groups = repmat(struct('centre_ms', 0, 'range_ms', [0 0], 'cluster_ids', []), 1, numel(centres));
    for g = 1:numel(centres)
        groups(g).centre_ms = centres(g);
        groups(g).range_ms = centres(g) + [-half, half];
        groups(g).cluster_ids = positions.cluster_id(positions.centre_ms == centres(g));
    end
end

%% LOCAL_FIT_GROUP Design, folds, fit and surrogates for the neurons sharing one window.
function out = local_fit_group(ds, params, group)
    groupParams = params;
    groupParams.kernel_range_ms = group.range_ms;
    design = csp_event_kernel_design(ds, groupParams, group.cluster_ids);

    %% outer folds: whole source trials, never split
    rows = design.analysis_rows;
    trialId = design.trial_id(rows);
    foldIndex = csp_group_cv(trialId, params.n_folds);
    if any(foldIndex <= 0)
        error('csp_run_event_kernel:unassignedRow', ...
            '%d analysis rows carry no source trial and cannot be folded.', ...
            nnz(foldIndex <= 0));
    end

    Z = design.Z(rows, :);
    R = design.R(rows, :);

    %% the fit and its variance partition
    fit = csp_event_kernel_fit(Z, R, design.block_of, foldIndex, trialId, groupParams);

    %% surrogate inference, keeping the raw scores so groups can be pooled
    [nullStats, nullArrays] = csp_event_kernel_null(design, foldIndex, fit, groupParams);

    out = struct('design', design, 'rows', rows, 'fold_index', foldIndex, 'Z', Z, ...
        'fit', fit, 'null', nullStats, 'null_arrays', nullArrays);
end

%% LOCAL_MERGE Every group's per-neuron and per-row outputs, placed in one neuron order.
%
% With one group (fixed mode) this reproduces that group's fit unchanged: the
% union of one tap grid and one row set is that grid and that row set, and the
% null keeps the group's own statistics.
function m = local_merge(fits, clusterIds, params)
    first = fits{1};
    if isempty(clusterIds)
        clusterIds = first.design.cluster_ids;
    end
    N = numel(clusterIds);
    B = numel(first.design.behaviours);
    sr = first.design.sr;

    %% common tap grid and row set: the union across windows
    % Taps are unioned as integer samples, then converted with the design's own
    % formula, so every group's taps_ms matches an entry of the union exactly.
    tapSamples = unique(cell2mat(cellfun(@(f) f.design.taps_samples(:)', fits', 'UniformOutput', false)));
    taps = tapSamples / sr * 1000;
    rows = unique(cell2mat(cellfun(@(f) f.rows(:), fits, 'UniformOutput', false)));
    L = numel(taps);
    U = numel(rows);
    nFolds = max(cellfun(@(f) size(f.fit.lambda_index, 2), fits));

    %% preallocate, NaN wherever a neuron's own window or rows do not reach
    m = struct();
    m.cluster_ids = clusterIds;
    m.taps_ms = taps;
    m.rows = rows;
    m.ev_full = nan(N, 1);
    m.ev_single = nan(N, B);
    m.ev_drop = nan(N, B);
    m.unique_ev = nan(N, B);
    m.shared_ev = nan(N, 1);
    m.kernels = nan(N, B, L);
    m.lambda_index = nan(N, nFolds);
    m.spike_counts = nan(N, 1);
    m.observed_rate = nan(U, N);
    m.predicted_rate = nan(U, N);
    m.trial_mean_rate = nan(U, N);
    m.channel_contribution = nan(U, N, B);
    m.window_of = zeros(N, 1);
    hasNull = first.null.computed;
    if hasNull
        nullFull = nan(N, 1, params.n_shuffle);
        nullUnique = nan(N, B, params.n_shuffle);
    end

    %% place each group's outputs
    for g = 1:numel(fits)
        f = fits{g};
        [~, who] = ismember(f.design.cluster_ids(:), clusterIds(:));
        [~, tapAt] = ismember(f.design.taps_samples(:)', tapSamples);
        [~, rowAt] = ismember(f.rows(:), rows);

        m.ev_full(who) = f.fit.ev_full;
        m.ev_single(who, :) = f.fit.ev_single;
        m.ev_drop(who, :) = f.fit.ev_drop;
        m.unique_ev(who, :) = f.fit.unique_ev;
        m.shared_ev(who) = f.fit.shared_ev;
        m.kernels(who, :, tapAt) = f.fit.kernels;
        m.lambda_index(who, 1:size(f.fit.lambda_index, 2)) = f.fit.lambda_index;
        m.spike_counts(who) = f.design.spike_counts(:);
        m.observed_rate(rowAt, who) = f.fit.response + f.fit.trial_mean;
        m.predicted_rate(rowAt, who) = f.fit.predicted + f.fit.trial_mean;
        m.trial_mean_rate(rowAt, who) = f.fit.trial_mean;
        m.channel_contribution(rowAt, who, :) = local_contributions(f.Z, f.design.block_of, ...
            f.fit.kernels, f.design.trial_id(f.rows));
        m.window_of(who) = g;
        if hasNull
            nullFull(who, :, :) = f.null_arrays.full;
            nullUnique(who, :, :) = f.null_arrays.unique;
        end
    end

    %% one inference family over the whole recording
    m.null = first.null;
    if hasNull && numel(fits) > 1
        m.null.full = csp_pls_null_statistics( ...
            m.ev_full, nullFull, params.null_alpha, params.multiple_comparison);
        m.null.unique = csp_pls_null_statistics( ...
            m.unique_ev, nullUnique, params.null_alpha, params.multiple_comparison);
    end

    %% per-group row accounting; one element and unchanged in fixed mode
    m.boundaries = cellfun(@(f) local_boundary_summary(f.design, f.fold_index), fits);

    %% keep the fixed-mode shapes exactly as a single design produces them
    if isscalar(fits)
        m.spike_counts = first.design.spike_counts;
    end
end

%% LOCAL_SOURCE_IDENTITY Enough of the positioning source (PLS or PSTH) to trace a positioned result back to it.
function identity = local_source_identity(source)
    identity = struct('dataset_id', source.dataset_id, 'params_id', '');
    if isfield(source, 'provenance') && isfield(source.provenance, 'params_id')
        identity.params_id = source.provenance.params_id;
    end
end

%% LOCAL_PEAK_SOURCE Normalise the chosen positioning source's per-neuron/channel peaks to what csp_event_kernel_positions expects.
%
% PLS and PSTH report the same idea -- which channel this neuron is best
% explained by, and at what lag -- under different field names. PLS:
% best_ev (held-out R2) / best_lag_ms per channel, from the onset lag scan.
% PSTH: peak_abs_z (surrogate z at that event's peak bin) / peak_lag_ms per
% event, from the event-locked window. Normalising here means
% csp_event_kernel_positions never has to know which source it was given.
function source = local_peak_source(windowSource, pls, psth)
    switch windowSource
        case 'pls'
            source = struct('cluster_ids', pls.cluster_ids, ...
                'behaviours', {pls.behaviours}, ...
                'best_ev', pls.best_ev, ...
                'best_lag_ms', pls.best_lag_ms);
        case 'psth'
            source = struct('cluster_ids', psth.cluster_ids, ...
                'behaviours', {psth.events}, ...
                'best_ev', psth.peak_abs_z, ...
                'best_lag_ms', psth.peak_lag_ms);
    end
end

%% LOCAL_CONTRIBUTIONS Each channel's own term of the fitted rate, per neuron.
%
% contribution(t, n, b) = sum_tau k_nb(tau) * event_b(t - tau), which is just the
% channel's columns of the design times that neuron's kernel for it. The four
% contributions plus the trial mean reconstruct the model's fitted rate, so a
% figure can stack them and show where each bump in the firing rate came from.
% They are centred exactly as the fit centred its predictors: each trial's own
% mean removed (csp_event_kernel_fit partials the trial out of Z before
% fitting), which also leaves the pooled mean at zero. A single global mean
% would leave every trial's own offset in the bands -- small for onset trains,
% but a whole posture offset for a continuous channel such as a joint angle.
function contributions = local_contributions(Z, blockOf, kernels, trialId)
    [nRows, ~] = size(Z);
    [N, B, ~] = size(kernels);

    %% remove each trial's own predictor mean, as the fit did
    Zc = Z;
    for g = unique(trialId(trialId > 0))'
        rows = trialId == g;
        Zc(rows, :) = Z(rows, :) - mean(Z(rows, :), 1);
    end

    contributions = zeros(nRows, N, B);
    for b = 1:B
        cols = blockOf == b;
        % squeeze() of an N x 1 x L slab already yields N x L, which is the
        % orientation the multiplication below needs.
        weights = reshape(kernels(:, b, :), N, []);
        contributions(:, :, b) = Zc(:, cols) * weights';
    end
end

%% LOCAL_PEAK_TAPS The tap at which each kernel reaches its largest absolute weight.
%
% Reported as a summary only. A flat or bimodal kernel has no meaningful peak,
% and neighbouring taps are correlated by the smoothness penalty, so this is not
% a latency with a standard error -- the same caveat the PLS lag scan carries.
% Taps outside a positioned neuron's own window are NaN and never chosen.
function peakMs = local_peak_taps(kernels, tapsMs)
    [N, B, ~] = size(kernels);
    peakMs = nan(N, B);
    for n = 1:N
        for b = 1:B
            trace = squeeze(kernels(n, b, :));
            if all(~isfinite(trace)); continue; end
            [~, idx] = max(abs(trace));
            peakMs(n, b) = tapsMs(idx);
        end
    end
end

%% LOCAL_BOUNDARY_SUMMARY Auditable accounting for the rows the model could use.
function summary = local_boundary_summary(design, foldIndex)
    summary = struct();
    summary.n_total_rows = design.n_timepoints;
    summary.n_behaviour_rows = design.n_behaviour_rows;
    summary.n_analysis_rows = design.n_analysis_timepoints;
    % The kernel window must sit wholly inside an observed segment, so the outer
    % max_tap of every segment is unusable. This is the cost of never treating an
    % unobserved stretch as "no event".
    summary.kernel_margin_samples = design.max_tap_samples;
    summary.kernel_margin_ms = design.max_tap_samples / design.sr * 1000;
    summary.excluded_fraction = ...
        1 - summary.n_analysis_rows / max(1, summary.n_behaviour_rows);
    summary.n_trials = numel(unique(design.trial_id(design.analysis_rows)));
    summary.n_folds = numel(unique(foldIndex));
    summary.rows_per_fold = accumarray(foldIndex, 1)';
    summary.n_predictor_columns = size(design.Z, 2);
end
