%% CSP_EVENT_KERNEL_NULL Segment-circular surrogate null for full and unique R2.
%
%   nullStats = csp_event_kernel_null(design, foldIndex, observedFit, params)
%   [nullStats, nullArrays] = csp_event_kernel_null(...)   % also the raw surrogate scores
%
% The seed and the rotation depend only on the events and segments, not on the
% neurons or the kernel window, so two designs of the same recording draw the
% same rotation at every surrogate index. That is what lets a positioned fit
% concatenate nullArrays across its window groups and correct once over the
% whole recording.
%
% Each surrogate rotates ALL behaviour channels together inside every observed
% segment, so the gait keeps its own event intervals, its channel order and its
% autocorrelation, and loses only its alignment to the neurons. The complete
% kernel fit is then repeated on the rotated events.
%
% TWO FAMILIES ARE CORRECTED SEPARATELY
%   full    one hypothesis per neuron: "coupled to the step cycle at all?"
%   unique  one per (neuron, channel): "does this channel carry something no
%           other channel does?"
% Mixing them would compare a neuron's unique variance against a null built
% mostly from full-model scores, which are far larger, and nothing would ever
% reach significance. Each family gets a max-statistic null over its own cells.
%
% The surrogates reuse the lambda the observed run chose for each neuron and
% fold rather than retuning. Retuning inside the null would cost a factor of
% (inner folds x grid size) for a quantity that barely moves between rotations
% of the same events.
%
% Author: Antoine Valera

function [nullStats, nullArrays] = csp_event_kernel_null(design, foldIndex, observedFit, params)
    arguments
        design struct
        foldIndex (:,1) double
        observedFit struct
        params struct
    end

    minShift = round(params.null_min_shift_ms * design.sr / 1000);

    %% default (uncomputed) result, returned as-is when n_shuffle < 1
    nullStats = struct('n_shuffle', params.n_shuffle, 'computed', false, ...
        'method', params.null_method, 'correction', params.multiple_comparison, ...
        'alpha', params.null_alpha, 'min_shift_samples', minShift, ...
        'full', [], 'unique', []);
    % The raw surrogate scores, for a caller that pools several designs of the
    % same recording into one family before correcting (positioned windows).
    nullArrays = struct('full', [], 'unique', []);
    if params.n_shuffle < 1
        return
    end
    if ~strcmp(params.null_method, 'segment_circular_shift')
        error('csp_event_kernel_null:unknownMethod', ...
            'Unknown null method ''%s''.', params.null_method);
    end
    if ~ismember(params.multiple_comparison, {'max_stat_fwer', 'none'})
        error('csp_event_kernel_null:unknownCorrection', ...
            'Unknown multiple-comparison correction ''%s''.', ...
            params.multiple_comparison);
    end

    rows = design.analysis_rows;
    R = design.R(rows, :);
    trialId = design.trial_id(rows);
    [N, B] = size(observedFit.unique_ev);

    nullFull = nan(N, 1, params.n_shuffle);
    nullUnique = nan(N, B, params.n_shuffle);
    stream = RandStream('twister', 'Seed', params.rng_seed);

    %% refit the whole model once per rotated copy of the events
    fprintf('csp_run_event_kernel: %d segment-circular surrogates', params.n_shuffle);
    for s = 1:params.n_shuffle
        shiftedEvents = csp_group_circular_shift(design.events, design.segment_id, ...
            stream, minShift);
        Zs = csp_event_kernel_predictors(shiftedEvents, design.taps_samples, ...
            design.segment_id);
        Zs = Zs(rows, :);

        %% drop rows a rotated missing sample now lands on
        % Onset trains have no missing samples, so this never triggers for them.
        % A continuous channel with a gap carries that gap along with the
        % rotation, onto analysis rows the observed fit used; those rows are
        % scored without, as the design drops the observed ones. Every fold must
        % survive, since the reused lambda is indexed by fold position.
        finiteRows = all(isfinite(Zs), 2);
        if all(finiteRows)
            surrogate = csp_event_kernel_fit(Zs, R, design.block_of, foldIndex, ...
                trialId, params, observedFit.lambda_index);
        else
            if ~isequal(unique(foldIndex(finiteRows & foldIndex > 0)), unique(foldIndex(foldIndex > 0)))
                error('csp_event_kernel_null:foldLost', ...
                    'Surrogate %d leaves an outer fold with no finite predictor row.', s);
            end
            surrogate = csp_event_kernel_fit(Zs(finiteRows, :), R(finiteRows, :), ...
                design.block_of, foldIndex(finiteRows), trialId(finiteRows), params, ...
                observedFit.lambda_index);
        end
        nullFull(:, 1, s) = surrogate.ev_full;
        nullUnique(:, :, s) = surrogate.unique_ev;

        if mod(s, 10) == 0; fprintf('.'); end
    end
    fprintf(' done\n');

    %% max-statistic inference, one family at a time
    nullStats.full = csp_pls_null_statistics( ...
        observedFit.ev_full, nullFull, params.null_alpha, params.multiple_comparison);
    nullStats.unique = csp_pls_null_statistics( ...
        observedFit.unique_ev, nullUnique, params.null_alpha, params.multiple_comparison);
    nullStats.computed = true;
    nullArrays = struct('full', nullFull, 'unique', nullUnique);
end
