%% CSP_KINEMATIC_STEP_AMPLITUDE Per-step real vs held-out-predicted kinematic amplitude, for significant neuron x behaviour pairs.
%
%   T = csp_kinematic_step_amplitude(design, foldIndex, params, significantPairs)
%   T = csp_kinematic_step_amplitude(design, foldIndex, params, significantPairs, 'amplitude_metric', 'max')
%
% Tests whether a neuron's apparent kinematic tuning is real step-to-step
% detail or just the step rhythm: a neuron that has only learned the average
% step shape predicts a near-constant amplitude every step regardless of how
% the real step varied, while a neuron tracking genuine kinematic detail
% should predict the real step-to-step variation.
%
% Refits the per-neuron PLS2 model exactly the way csp_pls2_analysis's
% per-neuron loop does -- same lag-major predictor bank, same csp_pls_fit call
% -- the one difference being that this keeps the held-out T x B prediction
% csp_pls2_analysis discards once it has used it to compute lag_effect.
%
% STEPS come from design.step_id -- the same same-limb-swing-onset step
% boundaries csp_pls_cv's cv_unit='step' mode already uses, not re-derived
% here. A step only contributes a row when every one of its dataset
% timepoints (not just the ones this design kept as analysis rows) survives
% into design.analysis_rows; a step truncated by a segment or lag-support
% boundary is dropped rather than scored on a partial window.
%
% SIGNIFICANTPAIRS is a containers.Map keyed by 'clusterId#behaviour' (see
% csp_run_kinematic_step_amplitude's local_pair_key/local_load_significant_pairs),
% built from the same kinematics dataset's own already-computed PLS null: the
% per-neuron joint model's full-model EV, max-stat FWER-corrected across every
% neuron x behaviour cell (csp_pls2_null.m's nullStats.p_value_fwer) -- the
% SAME significance test the rest of the paper's kinematics figures
% (fig_kinematic_group_map, fig_group_channel_pairs) already use. Only pairs
% present as a true-valued key are scored; this used to be a plain held-out-EV
% cutoff, which is a different and much looser question ("did the model beat
% baseline by 5 percentage points" rather than "did the model beat a shuffled
% null").
%
% 'amplitude_metric' is 'range' (max minus min within the step, default --
% insensitive to a constant offset between real and predicted units) or 'max'
% (the raw peak value).
%
% OUTPUT
%   T   one row per (cluster_id x behaviour x step): cluster_id, behaviour,
%       ev (that pair's held-out EV, repeated on every one of its rows),
%       step_id, real_amplitude, predicted_amplitude
%
% Author: Antoine Valera

function T = csp_kinematic_step_amplitude(design, foldIndex, params, significantPairs, varargin)
    arguments
        design struct
        foldIndex (:,1) double
        params struct
        significantPairs containers.Map
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('amplitude_metric', 'range'), ...
        'csp_kinematic_step_amplitude', varargin);
    validatestring(opts.amplitude_metric, {'range', 'max'});

    %% same rows, targets and lag-major predictor bank csp_pls2_analysis fits on
    rows = design.analysis_rows;
    Y = design.Y(rows, :);
    nNeurons = size(design.X, 2);
    nBehaviours = size(Y, 2);
    nLags = numel(design.lags_samples);

    Xall = nan(numel(rows), nNeurons * nLags);
    for li = 1:nLags
        shifted = csp_shift_matrix(design.X, design.lags_samples(li), design.ephys_segment_id);
        columns = (li - 1) * nNeurons + (1:nNeurons);
        Xall(:, columns) = shifted(rows, :);
    end

    %% steps whose every dataset timepoint survived into the analysis rows
    stepId = design.step_id(rows);
    validSteps = local_complete_steps(design.step_id, stepId);

    %% one PLS2 fit per neuron; keep only (neuron, behaviour) pairs significant elsewhere in this run
    resultRows = {};
    for n = 1:nNeurons
        columns = n:nNeurons:size(Xall, 2);
        [evN, prediction] = csp_pls_fit(Xall(:, columns), Y, foldIndex, ...
            params.n_components, params.component_rule, [], true);
        for b = 1:nBehaviours
            key = local_pair_key(design.cluster_ids(n), design.behaviours{b});
            if ~isKey(significantPairs, key) || ~significantPairs(key) || isempty(validSteps)
                continue
            end
            resultRows{end+1} = local_step_table(design.cluster_ids(n), design.behaviours{b}, ...
                evN(b), stepId, validSteps, Y(:, b), prediction(:, b), opts.amplitude_metric); %#ok<AGROW>
        end
    end

    if isempty(resultRows)
        T = table('Size', [0, 6], ...
            'VariableTypes', {'double', 'cell', 'double', 'double', 'double', 'double'}, ...
            'VariableNames', {'cluster_id', 'behaviour', 'ev', 'step_id', ...
                'real_amplitude', 'predicted_amplitude'});
        return
    end
    T = vertcat(resultRows{:});
end

%% LOCAL_COMPLETE_STEPS Step ids whose every dataset timepoint (not just the analysis rows) is present.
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

%% LOCAL_STEP_TABLE One row per valid step for one (cluster, behaviour) pair.
function rowsOut = local_step_table(clusterId, behaviour, ev, stepId, validSteps, realY, predY, metric)
    n = numel(validSteps);
    realAmp = nan(n, 1);
    predAmp = nan(n, 1);
    for i = 1:n
        inStep = stepId == validSteps(i);
        realAmp(i) = local_amplitude(realY(inStep), metric);
        predAmp(i) = local_amplitude(predY(inStep), metric);
    end
    rowsOut = table(repmat(clusterId, n, 1), repmat({behaviour}, n, 1), repmat(ev, n, 1), ...
        validSteps(:), realAmp, predAmp, 'VariableNames', ...
        {'cluster_id', 'behaviour', 'ev', 'step_id', 'real_amplitude', 'predicted_amplitude'});
end

%% LOCAL_AMPLITUDE 'range' (max - min) or 'max' (raw peak) over one step's samples.
function a = local_amplitude(v, metric)
    if strcmp(metric, 'max')
        a = max(v);
    else
        a = max(v) - min(v);
    end
end

%% LOCAL_PAIR_KEY containers.Map key for one (cluster, behaviour) pair -- must match
% csp_run_kinematic_step_amplitude's own local_pair_key exactly, since that is
% what builds the significantPairs map this file only reads.
function key = local_pair_key(clusterId, behaviour)
    key = sprintf('%d#%s', clusterId, behaviour);
end
