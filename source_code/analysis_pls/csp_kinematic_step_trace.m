%% CSP_KINEMATIC_STEP_TRACE Continuous real-vs-predicted trace for one neuron, windowed on its most varied steps.
%
%   trace = csp_kinematic_step_trace(design, foldIndex, params, clusterId, behaviour)
%   trace = csp_kinematic_step_trace(design, foldIndex, params, clusterId, behaviour, 'window_n_steps', 8)
%   trace = csp_kinematic_step_trace(..., 'require_predicted_variation', true)
%
% Refits that one neuron's PLS2 model exactly as csp_kinematic_step_amplitude
% does (same lag-major predictor bank, same csp_pls_fit call), then picks the
% best 'window_n_steps' CONSECUTIVE complete steps to display: consecutive
% step ids whose underlying dataset samples are also physically contiguous
% (no segment/trial boundary between them, so the plotted time axis is real
% elapsed time, not steps from two different trials stitched together), scored
% by how much the REAL per-step amplitude varies across the window -- the
% window most likely to visibly show whether a neuron's prediction tracks
% that variation or not. Falls back to shorter windows (down to 4 steps) if
% no run of the requested length is physically contiguous anywhere in the
% dataset.
%
% With 'require_predicted_variation' true (for the 'good' story -- see
% csp_run_kinematic_step_amplitude), a window scoring high on real-amplitude
% range alone is not enough: the window is also rejected unless its predicted
% amplitudes are themselves positively correlated with its real ones. A
% neuron can be a genuinely good pick overall while still having some windows
% where the local prediction happens not to move -- displaying one of those
% would look flat regardless of how well-chosen the neuron was. Left false
% (the default, and what the 'rhythm' story wants), the window is scored on
% real-amplitude range alone, same as before.
%
% OUTPUT (struct)
%   cluster_id, behaviour, ev   identity and this pair's held-out EV
%   time_ms                     time axis, starting at 0, for the window
%   real, predicted             the two traces over that window
%   step_id                     step id at each sample, for marking boundaries
%   step_boundaries_ms          time_ms of each step's first sample (for xline)
%
% Author: Antoine Valera

function trace = csp_kinematic_step_trace(design, foldIndex, params, clusterId, behaviour, varargin)
    arguments
        design struct
        foldIndex (:,1) double
        params struct
        clusterId (1,1) double
        behaviour (1,:) char
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('window_n_steps', 10, 'amplitude_metric', 'range', ...
        'require_predicted_variation', false), 'csp_kinematic_step_trace', varargin);

    n = find(design.cluster_ids == clusterId, 1);
    if isempty(n)
        error('csp_kinematic_step_trace:unknownCluster', ...
            'cluster_id %d is not in this design.', clusterId);
    end
    b = find(strcmp(design.behaviours, behaviour), 1);
    if isempty(b)
        error('csp_kinematic_step_trace:unknownBehaviour', ...
            'Behaviour ''%s'' is not in this design.', behaviour);
    end

    %% same rows, target and lag-major predictor bank as csp_kinematic_step_amplitude
    rows = design.analysis_rows;
    Y = design.Y(rows, :);
    nNeurons = size(design.X, 2);
    nLags = numel(design.lags_samples);

    Xall = nan(numel(rows), nNeurons * nLags);
    for li = 1:nLags
        shifted = csp_shift_matrix(design.X, design.lags_samples(li), design.ephys_segment_id);
        columns = (li - 1) * nNeurons + (1:nNeurons);
        Xall(:, columns) = shifted(rows, :);
    end
    columns = n:nNeurons:size(Xall, 2);
    [evN, prediction] = csp_pls_fit(Xall(:, columns), Y, foldIndex, ...
        params.n_components, params.component_rule, [], true);

    stepId = design.step_id(rows);
    validSteps = local_complete_steps(design.step_id, stepId);

    %% widest, most-varied physically-contiguous window this pair's steps allow
    windowN = min(opts.window_n_steps, numel(validSteps));
    winSteps = [];
    while windowN >= 4 && isempty(winSteps)
        winSteps = local_best_window(design.step_id, rows, validSteps, stepId, ...
            Y(:, b), prediction(:, b), windowN, opts.amplitude_metric, opts.require_predicted_variation);
        windowN = windowN - 1;
    end
    if isempty(winSteps)
        error('csp_kinematic_step_trace:noWindow', ...
            'No physically-contiguous run of >= 4 complete steps found for cluster %d, %s.', ...
            clusterId, behaviour);
    end
    winRows = ismember(stepId, winSteps);

    trace = struct();
    trace.cluster_id = clusterId;
    trace.behaviour = behaviour;
    trace.ev = evN(b);
    trace.step_id = stepId(winRows);
    trace.time_ms = (0:nnz(winRows) - 1)' / design.sr * 1000;
    trace.real = Y(winRows, b);
    trace.predicted = prediction(winRows, b);
    stepStarts = [true; diff(trace.step_id) ~= 0];
    trace.step_boundaries_ms = trace.time_ms(stepStarts);
end

%% LOCAL_COMPLETE_STEPS Step ids whose every dataset timepoint (not just the analysis rows) is present.
% Duplicated from csp_kinematic_step_amplitude.m rather than shared: both are
% short, and the two functions' completeness checks operate on different
% inputs (this one only needs it to pick candidate steps, not to build rows).
function ids = local_complete_steps(fullStepId, rowsStepId)
    full = fullStepId(fullStepId > 0);
    if isempty(full)
        ids = zeros(0, 1);
        return
    end
    counts = accumarray(full, 1);
    keptCounts = accumarray(rowsStepId(rowsStepId > 0), 1, size(counts));
    ids = find(counts > 0 & counts == keptCounts);
end

%% LOCAL_BEST_WINDOW The physically-contiguous run of N valid steps with the most real-amplitude variation.
%
% When requirePredictedVariation is true, a window is only a candidate at all
% if its predicted per-step amplitudes are themselves positively correlated
% with its real ones -- otherwise the window with the biggest real swings
% could still be one where this neuron's local prediction happens to sit
% flat, which would misrepresent even a genuinely good pair.
function winSteps = local_best_window(fullStepId, rows, validSteps, stepId, realCol, predCol, ...
        n, metric, requirePredictedVariation)
    v = sort(validSteps(:))';
    bestScore = -Inf;
    winSteps = [];
    for i = 1:(numel(v) - n + 1)
        candidate = v(i:i + n - 1);
        if any(diff(candidate) ~= 1)
            continue   % not consecutive step ids
        end
        rawFirst = find(fullStepId == candidate(1), 1, 'first');
        rawLast = find(fullStepId == candidate(end), 1, 'last');
        rawRange = rawFirst:rawLast;
        % Physically contiguous only if that raw index span is EXACTLY these
        % steps' samples, in order, with nothing else (a different step, or a
        % gap) between them -- otherwise "consecutive step ids" can still
        % straddle a segment/trial boundary the id counter carried across.
        if ~isequal(unique(fullStepId(rawRange))', candidate) || ~all(ismember(rawRange, rows))
            continue
        end
        amps = arrayfun(@(id) local_amplitude(realCol(stepId == id), metric), candidate);
        if requirePredictedVariation
            predAmps = arrayfun(@(id) local_amplitude(predCol(stepId == id), metric), candidate);
            if numel(unique(predAmps)) < 2
                continue   % flat prediction across this window -- would misrepresent the pair
            end
            % Keep the example-window criterion on the same Pearson scale as
            % the per-pair statistics and population figure.
            localR = corr(amps(:), predAmps(:), 'Type', 'Pearson');
            if ~isfinite(localR) || localR <= 0
                continue   % prediction doesn't track real variation in this window
            end
        end
        score = range(amps);
        if score > bestScore
            bestScore = score;
            winSteps = candidate;
        end
    end
end

%% LOCAL_AMPLITUDE 'range' (max - min) or 'max' (raw peak) over one step's samples.
function a = local_amplitude(v, metric)
    if strcmp(metric, 'max')
        a = max(v);
    else
        a = max(v) - min(v);
    end
end
