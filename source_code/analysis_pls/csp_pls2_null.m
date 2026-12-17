%% CSP_PLS2_NULL Segment-local circular-shift null for the canonical per-neuron PLS model.
%
%   nullStats = csp_pls2_null(design, foldIndex, observedPls2, params)
%
% The population-level zero/optimal/all-lag joint EV stays descriptive only --
% there is no population-level null in this codebase. Two things ARE
% null-tested, from the same segment-circular-shift surrogates
% (csp_pls_null_surrogate_y) in one shuffle loop:
%
%   nullStats            the per-neuron joint model's full-model EV
%                         (observedPls2.per_neuron.ev, one value per neuron x
%                         behaviour), max-statistic FWER-corrected across every
%                         neuron x behaviour cell -- as before.
%   nullStats.lag        each neuron's per-lag attribution
%                         (observedPls2.per_neuron.lag_effect), corrected
%                         separately per neuron x behaviour with LAG as the
%                         family: the threshold for one neuron's lag profile
%                         comes only from that neuron's own null draws' max
%                         over lags, not from other neurons. This answers "is
%                         this specific lag distinguishable from the best of
%                         this neuron's own noise", which is a different, and
%                         narrower, question than "is this neuron predictive
%                         at all" (nullStats above). nullStats.lag.p_value_at_peak
%                         is that same per-lag result read at the neuron's own
%                         best_lag_idx -- not a separate test -- so it answers
%                         "is there a genuine winner among this neuron's lags,"
%                         cheaply, from the same computation.
%
%   CAVEAT. Adjacent lags are near-duplicate predictors (shifting a spike
%   train by 10-20 ms barely changes it), and lag_effect is a within-model
%   attribution over that collinear bank -- so a single lag clearing
%   nullStats.lag should be read as "the effect sits somewhere in this
%   neighbourhood," not as evidence for that exact millisecond over its
%   immediate neighbours.
%
% EFFICIENCY. A naive null would re-run each neuron's full nested-CV PLS2 fit
% (inner-fold component tuning) once per shuffle -- the single most expensive
% part of the point estimate, paid n_neurons x n_shuffle times over. Instead,
% every neuron's own OBSERVED component count (the mode across its outer
% folds) is fixed for every null replicate, via csp_pls_fit's negative
% nComponents convention, so a null shuffle only pays for one untuned fit per
% neuron. The lagged predictor bank (Xall) does not depend on the response, so
% it is built once here and reused unchanged across every shuffle rather than
% rebuilt per replicate. The per-lag attribution is a byproduct of that same
% fit (csp_pls_fit's 5th output), not an extra fit, so testing it costs
% negligibly more than testing the full-model EV alone.
%
% Author: Antoine Valera

function nullStats = csp_pls2_null(design, foldIndex, observedPls2, params)
    arguments
        design struct
        foldIndex (:,1) double
        observedPls2 struct
        params struct
    end

    %% default (uncomputed) result, returned as-is when n_shuffle < 1
    lagStats = struct('threshold', [], 'threshold_raw', [], 'threshold_fwer', [], ...
        'p_value', [], 'p_value_raw', [], 'p_value_fwer', [], 'p_value_at_peak', [], ...
        'family_size', [], 'computed', false);
    nullStats = struct('n_shuffle', params.n_shuffle, 'threshold', [], ...
        'threshold_raw', [], 'threshold_fwer', [], 'p_value', [], ...
        'p_value_raw', [], 'p_value_fwer', [], 'computed', false, ...
        'method', params.null_method, 'correction', params.multiple_comparison, ...
        'alpha', params.null_alpha, 'family_size', 0, ...
        'min_shift_samples', round(params.null_min_shift_ms * design.sr / 1000), ...
        'lag', lagStats);
    if params.n_shuffle < 1
        return
    end
    if ~strcmp(params.null_method, 'segment_circular_shift')
        error('csp_pls2_null:unknownMethod', ...
            'Unknown PLS null method ''%s''.', params.null_method);
    end
    if ~ismember(params.multiple_comparison, {'max_stat_fwer', 'none'})
        error('csp_pls2_null:unknownCorrection', ...
            'Unknown PLS multiple-comparison correction ''%s''.', ...
            params.multiple_comparison);
    end

    %% rebuild the response-independent lagged predictor bank once
    rows = design.analysis_rows;
    [nNeurons, nBehaviours] = size(observedPls2.per_neuron.ev);
    nLags = numel(design.lags_samples);
    Xall = local_predictor_bank(design, rows, nNeurons, nLags);

    %% fix every neuron's component count at its observed (modal, per-fold) value
    ncFixed = nan(nNeurons, 1);
    for n = 1:nNeurons
        byFold = observedPls2.per_neuron.n_components(:, n);
        byFold = byFold(isfinite(byFold));
        if isempty(byFold)
            ncFixed(n) = 0;
        else
            ncFixed(n) = mode(byFold);
        end
    end

    nullGroupId = csp_pls_null_groups(design);
    nShuffle = params.n_shuffle;
    rngSeed = params.rng_seed;
    minShiftSamples = nullStats.min_shift_samples;
    rule = params.component_rule;

    nullEv = nan(nNeurons, nBehaviours, nShuffle);
    % lag_effect is the same drop-one-lag attribution csp_pls2_analysis.m
    % computes for the observed fit -- one page per shuffle, so it can be
    % corrected against its own null exactly like nullEv is below.
    nullLagEffect = nan(nNeurons, nBehaviours, nLags, nShuffle);
    fprintf('csp_run_pls: %d PLS2 per-neuron surrogates (parallel)...', nShuffle);
    parfor s = 1:nShuffle
        stream = RandStream.create('mrg32k3a', 'Seed', rngSeed, ...
            'NumStreams', nShuffle, 'StreamIndices', s);
        shuffledYFull = csp_pls_null_surrogate_y( ...
            design, params, nullGroupId, minShiftSamples, stream);
        Yperm = shuffledYFull(rows, :);
        evShuffle = nan(nNeurons, nBehaviours);
        lagEffectShuffle = nan(nNeurons, nBehaviours, nLags);
        for n = 1:nNeurons
            columns = n:nNeurons:size(Xall, 2);
            [evShuffle(n, :), lagEffectShuffle(n, :, :)] = local_fixed_fit( ...
                Xall(:, columns), Yperm, foldIndex, ncFixed(n), rule, nLags);
        end
        nullEv(:, :, s) = evShuffle;
        nullLagEffect(:, :, :, s) = lagEffectShuffle;
    end
    fprintf(' done\n');

    %% derive raw and FWER-corrected thresholds/p-values from the surrogate pool
    inference = csp_pls_null_statistics( ...
        observedPls2.per_neuron.ev, nullEv, params.null_alpha, params.multiple_comparison);
    nullStats.threshold = inference.threshold;
    nullStats.threshold_raw = inference.threshold_raw;
    nullStats.threshold_fwer = inference.threshold_fwer;
    nullStats.p_value = inference.p_value;
    nullStats.p_value_raw = inference.p_value_raw;
    nullStats.p_value_fwer = inference.p_value_fwer;
    nullStats.family_size = inference.family_size;
    nullStats.computed = true;

    %% per-lag null: family = this neuron x behaviour's own lags, not other neurons
    nullStats.lag = local_lag_null_statistics( ...
        observedPls2.per_neuron.lag_effect, nullLagEffect, ...
        observedPls2.per_neuron.best_lag_idx, params.null_alpha, params.multiple_comparison);
end

%% LOCAL_LAG_NULL_STATISTICS One max-stat-over-lags correction per neuron x behaviour.
%
% csp_pls_null_statistics pools every cell of its OBSERVEDPEAK argument into
% one joint null (see its own header), so calling it once per neuron x
% behaviour cell -- rather than once for the whole array, as nullStats above
% does -- makes LAG the family being corrected over, instead of neuron x
% behaviour. That is a different, narrower claim: "this lag beats the best of
% this neuron's own noise," not "this neuron predicts something at all."
function lagStats = local_lag_null_statistics(observedLagEffect, nullLagEffect, bestLagIdx, alpha, correction)
    [nNeurons, nBehaviours, nLags] = size(observedLagEffect);
    nShuffle = size(nullLagEffect, 4);

    threshold = nan(nNeurons, nBehaviours, nLags);
    thresholdRaw = nan(nNeurons, nBehaviours, nLags);
    thresholdFwer = nan(nNeurons, nBehaviours, nLags);
    pValue = nan(nNeurons, nBehaviours, nLags);
    pValueRaw = nan(nNeurons, nBehaviours, nLags);
    pValueFwer = nan(nNeurons, nBehaviours, nLags);
    familySize = nan(nNeurons, nBehaviours);

    for n = 1:nNeurons
        for b = 1:nBehaviours
            observedRow = reshape(observedLagEffect(n, b, :), 1, nLags);
            nullBlock = reshape(nullLagEffect(n, b, :, :), 1, nLags, nShuffle);
            cellInference = csp_pls_null_statistics(observedRow, nullBlock, alpha, correction);
            threshold(n, b, :) = cellInference.threshold;
            thresholdRaw(n, b, :) = cellInference.threshold_raw;
            thresholdFwer(n, b, :) = cellInference.threshold_fwer;
            pValue(n, b, :) = cellInference.p_value;
            pValueRaw(n, b, :) = cellInference.p_value_raw;
            pValueFwer(n, b, :) = cellInference.p_value_fwer;
            familySize(n, b) = cellInference.family_size;
        end
    end

    %% the peak's own p-value, read off the per-lag result -- not a separate test
    pValueAtPeak = nan(nNeurons, nBehaviours);
    for n = 1:nNeurons
        for b = 1:nBehaviours
            idx = bestLagIdx(n, b);
            if isfinite(idx)
                pValueAtPeak(n, b) = pValue(n, b, idx);
            end
        end
    end

    lagStats = struct('threshold', threshold, 'threshold_raw', thresholdRaw, ...
        'threshold_fwer', thresholdFwer, 'p_value', pValue, 'p_value_raw', pValueRaw, ...
        'p_value_fwer', pValueFwer, 'p_value_at_peak', pValueAtPeak, ...
        'family_size', familySize, 'computed', true);
end

%% LOCAL_PREDICTOR_BANK Segment-safe lagged predictor bank: lag-major, then neuron.
% Response-independent, so built once and shared by every null shuffle. Mirrors
% csp_pls2_analysis's own construction exactly.
function Xall = local_predictor_bank(design, rows, nNeurons, nLags)
    T = numel(rows);
    Xall = nan(T, nNeurons * nLags);
    for li = 1:nLags
        shifted = csp_shift_matrix( ...
            design.X, design.lags_samples(li), design.ephys_segment_id);
        columns = (li - 1) * nNeurons + (1:nNeurons);
        Xall(:, columns) = shifted(rows, :);
    end
end

%% LOCAL_FIXED_FIT One neuron's held-out EV and per-lag attribution at a fixed component count.
% csp_pls_fit's negative-nComponents convention cannot express "exactly zero
% components" (it requires a nonzero value), so the intercept-only baseline --
% the fold-train mean, scored on the fold-test rows -- is reproduced directly
% for a neuron whose observed model never picked a component. No lag
% contributes anything in that baseline, so its lag_effect is exactly zero for
% every lag -- mirroring csp_pls_fit's own nc==0 convention of a zero
% predictor_contribution (see csp_pls_fit.m).
function [evN, lagEffectN] = local_fixed_fit(Xneuron, Yperm, foldIndex, nc, rule, nLags)
    nBehaviours = size(Yperm, 2);
    if nc <= 0
        outerFolds = unique(foldIndex);
        predicted = nan(size(Yperm));
        for f = 1:numel(outerFolds)
            test = foldIndex == outerFolds(f);
            train = ~test;
            if ~any(train) || ~any(test); continue; end
            predicted(test, :) = repmat(mean(Yperm(train, :), 1), sum(test), 1);
        end
        evN = csp_explained_variance(Yperm, predicted);
        lagEffectN = zeros(1, nBehaviours, nLags);
    else
        [evN, predicted, ~, ~, diagnostics] = csp_pls_fit( ...
            Xneuron, Yperm, foldIndex, -nc, rule, [], true);
        contribution = diagnostics.predictor_contribution;   % T x nLags x nBehaviours
        lagEffectN = nan(1, nBehaviours, nLags);
        for b = 1:nBehaviours
            for li = 1:nLags
                withoutLag = predicted(:, b) - contribution(:, li, b);
                lagEffectN(1, b, li) = evN(b) - csp_explained_variance(Yperm(:, b), withoutLag);
            end
        end
    end
end
