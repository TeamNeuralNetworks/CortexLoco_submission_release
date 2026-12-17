%% CSP_PLS2_ANALYSIS Canonical joint multi-output PLS analysis.
%
% This is the sole PLS analysis in the restructured pipeline: it asks how well
% one shared neural representation predicts the complete behavioural vector.
% Responses are standardized on training-fold statistics so channels expressed
% in different physical units contribute equally to the latent-component
% selection.
%
% Population models are fitted at zero lag, one jointly selected lag per
% neuron, and every lag of every neuron. Per-neuron PLS enters all lags of one
% neuron simultaneously. A lag's effect is the drop in held-out EV after
% subtracting that lag's fitted contribution from the joint prediction; it is
% an attribution inside the fitted model, not a separate one-predictor fit.
%
% ZERO-COMPONENT NEURONS. csp_pls_fit's own cross-validated component count is
% shared across every behaviour column for a given neuron (one joint
% decomposition, not one fit per behaviour). When that count comes back 0 in
% EVERY outer fold, the neuron's prediction for every behaviour is the
% training-fold mean -- no neuron-behaviour relationship was ever fitted, in
% any fold. The resulting per_neuron.ev is then a near-zero, sign-arbitrary
% number describing how well "predict the mean" happens to generalize for
% that behaviour, not evidence of coupling -- and it can still occasionally
% clear a permutation null built from equally uninformative shuffles.
% per_neuron.ev/joint_ev are NaN'd for exactly those neurons (all behaviours,
% since the 0-component decision is shared across them) so nothing
% downstream -- the significance test, "preferred behaviour" selection, any
% figure -- can mistake a neuron that PLS explicitly declined to fit for a
% real result. Scoped per neuron: it never touches another neuron's own
% (independently fitted) components, ev, or preferred behaviour.

function [results, traces] = csp_pls2_analysis(design, foldIndex, params)
    arguments
        design struct
        foldIndex (:,1) double
        params struct
    end

    rows = design.analysis_rows;
    Xzero = design.X(rows, :);
    Y = design.Y(rows, :);
    [T, nNeurons] = size(Xzero);
    nBehaviours = size(Y, 2);
    nLags = numel(design.lags_samples);
    if nBehaviours < 2
        error('csp_pls2_analysis:singleResponse', ...
            'PLS2 requires at least two behavioural response channels.');
    end

    %% Segment-safe lagged predictor bank: lag-major, then neuron.
    Xall = nan(T, nNeurons * nLags);
    for li = 1:nLags
        shifted = csp_shift_matrix( ...
            design.X, design.lags_samples(li), design.ephys_segment_id);
        columns = (li - 1) * nNeurons + (1:nNeurons);
        Xall(:, columns) = shifted(rows, :);
    end

    %% Population PLS2 models.
    [zeroEv, zeroPred, zeroNc, zeroCurve] = csp_pls_fit( ...
        Xzero, Y, foldIndex, params.n_components, params.component_rule, [], true);
    [optimalEv, optimalPred, optimalNc, optimalLagMs] = local_joint_optimal( ...
        design, foldIndex, params);
    [allEv, allPred, allNc, allCurve] = csp_pls_fit( ...
        Xall, Y, foldIndex, params.n_components, params.component_rule, [], true);

    population = struct();
    population.zero_lag_ev = zeroEv;
    population.optimal_lag_ev = optimalEv;
    population.all_lag_ev = allEv;
    population.zero_lag_joint_ev = mean(zeroEv, 'omitnan');
    population.optimal_lag_joint_ev = mean(optimalEv, 'omitnan');
    population.all_lag_joint_ev = mean(allEv, 'omitnan');
    population.optimal_lag_ms = optimalLagMs;
    population.n_components = params.n_components;
    population.n_components_zero = zeroNc;
    population.n_components_optimal = optimalNc;
    population.n_components_all = allNc;
    population.cv_curve_zero = zeroCurve;
    population.cv_curve_all = allCurve;
    population.cv_curve_components = (0:abs(params.n_components))';

    %% Per-neuron PLS2: all lags jointly, all behaviours jointly.
    ev = nan(nNeurons, nBehaviours);
    jointEv = nan(nNeurons, 1);
    lagEffect = nan(nNeurons, nBehaviours, nLags);
    bestLagIdx = nan(nNeurons, nBehaviours);
    bestLagMs = nan(nNeurons, nBehaviours);
    nFolds = numel(unique(foldIndex));
    nComponents = nan(nFolds, nNeurons);

    for n = 1:nNeurons
        columns = n:nNeurons:size(Xall, 2);
        Xneuron = Xall(:, columns);
        [evN, prediction, ncN, ~, diagnostics] = csp_pls_fit( ...
            Xneuron, Y, foldIndex, params.n_components, ...
            params.component_rule, [], true);
        ev(n, :) = evN;
        jointEv(n) = mean(evN, 'omitnan');
        nComponents(:, n) = ncN(:);

        % See "ZERO-COMPONENT NEURONS" above: every outer fold chose the
        % intercept-only model for this neuron, so none of its behaviours'
        % ev reflects a fitted relationship -- NaN them rather than leave a
        % noise-floor number that can pass for one. lag_effect/best_lag_*
        % need no matching change: they already come out NaN for these
        % neurons via the flat-profile check below (lag_effect is
        % identically 0 at every lag when there are no components to
        % attribute, so lagRange collapses under its existing eps guard).
        if all(ncN == 0)
            ev(n, :) = NaN;
            jointEv(n) = NaN;
        end

        contribution = diagnostics.predictor_contribution;
        for b = 1:nBehaviours
            for li = 1:nLags
                withoutLag = prediction(:, b) - contribution(:, li, b);
                lagEffect(n, b, li) = evN(b) - ...
                    csp_explained_variance(Y(:, b), withoutLag);
            end
        end
        % A flat lag_effect profile has no preferred lag.  MATLAB's max()
        % otherwise resolves the tie to the first grid point (-400 ms by
        % default), which looks like a real early-lag finding in downstream
        % maps and overlays.  Preserve the profile itself, but leave its
        % nominal peak undefined.
        [peakEffect, idx] = max(lagEffect(n, :, :), [], 3, 'omitnan');
        lagRange = max(lagEffect(n, :, :), [], 3, 'omitnan') - ...
            min(lagEffect(n, :, :), [], 3, 'omitnan');
        peakEffect = reshape(peakEffect, 1, []);
        lagRange = reshape(lagRange, 1, []);
        idx = reshape(double(idx), 1, []);
        noAttribution = ~isfinite(peakEffect) | ...
            lagRange < 10 * eps(max(abs(peakEffect), 1));
        idx(noAttribution) = NaN;
        bestLagIdx(n, :) = idx;
        valid = ~isnan(idx);
        bestLagMs(n, valid) = design.lags_ms(idx(valid));
    end

    [~, preferred] = max(ev, [], 2, 'omitnan');
    % max(...,'omitnan') falls back to index 1 -- not NaN -- when a whole row
    % is NaN, since there is nothing left to compare once every candidate is
    % omitted. That default would otherwise hand a zero-component neuron
    % (see "ZERO-COMPONENT NEURONS" above) an arbitrary "preferred" behaviour
    % it never actually fitted; some downstream consumers of .preferred read
    % it unconditionally, without also checking significance.
    preferred(all(isnan(ev), 2)) = NaN;
    perNeuron = struct();
    perNeuron.ev = ev;
    perNeuron.joint_ev = jointEv;
    perNeuron.lag_effect = lagEffect;
    perNeuron.peak_contribution_lag_idx = bestLagIdx;
    perNeuron.peak_contribution_lag_ms = bestLagMs;
    % Compatibility aliases for the first schema-2 development artifacts. These
    % are contribution maxima, not independently estimated preferred latencies.
    perNeuron.best_lag_idx = bestLagIdx;
    perNeuron.best_lag_ms = bestLagMs;
    perNeuron.preferred = preferred;
    perNeuron.n_components = nComponents;

    results = struct();
    results.definition = ['Joint multi-output PLS; response channels scaled ' ...
        'within training folds; joint EV is the mean held-out EV across channels.'];
    results.response_scaling = 'training_fold_zscore';
    results.joint_ev_definition = 'arithmetic mean of output-specific held-out EV';
    results.population = population;
    results.per_neuron = perNeuron;

    traces = struct();
    traces.observed = Y;
    traces.zero_lag = zeroPred;
    traces.optimal_lag = optimalPred;
    traces.all_lag = allPred;
end

%% LOCAL_JOINT_OPTIMAL Choose one lag per neuron from multivariate training correlation.
function [ev, prediction, ncByFold, lagMs] = local_joint_optimal(design, foldIndex, params)
    rows = design.analysis_rows;
    Y = design.Y(rows, :);
    nNeurons = size(design.X, 2);
    folds = unique(foldIndex);
    prediction = nan(size(Y));
    ncByFold = nan(numel(folds), 1);
    chosenLagIdx = nan(nNeurons, numel(folds));

    for f = 1:numel(folds)
        test = foldIndex == folds(f);
        train = ~test;
        bestScore = -inf(1, nNeurons);
        bestIdx = ones(1, nNeurons);

        for li = 1:numel(design.lags_samples)
            shifted = csp_shift_matrix(design.X, design.lags_samples(li), ...
                design.ephys_segment_id);
            score = local_multivariate_correlation_score( ...
                shifted(rows(train), :), Y(train, :));
            better = score > bestScore;
            bestScore(better) = score(better);
            bestIdx(better) = li;
        end
        % A neuron with zero variance in every shifted training column ties at
        % score 0 for every lag; keep MATLAB's deterministic first-lag tie-break
        % rather than reporting the lag as undefined.
        chosenLagIdx(:, f) = double(bestIdx(:));

        Xoptimal = nan(numel(rows), nNeurons);
        for n = 1:nNeurons
            shifted = csp_shift_matrix(design.X(:, n), ...
                design.lags_samples(bestIdx(n)), design.ephys_segment_id);
            Xoptimal(:, n) = shifted(rows);
        end
        [~, foldPrediction, nc] = csp_pls_fit(Xoptimal, Y, foldIndex, ...
            params.n_components, params.component_rule, folds(f), true);
        prediction(test, :) = foldPrediction(test, :);
        ncByFold(f) = nc(1);
    end

    ev = csp_explained_variance(Y, prediction);
    % Report the modal lag across folds, so the summary reflects a stable
    % choice rather than one fold's accident.
    lagMs = nan(nNeurons, 1);
    for n = 1:nNeurons
        idx = chosenLagIdx(n, isfinite(chosenLagIdx(n, :)));
        if ~isempty(idx)
            lagMs(n) = design.lags_ms(mode(idx));
        end
    end
end

%% LOCAL_MULTIVARIATE_CORRELATION_SCORE Equal-weight RMS correlation over outputs.
function score = local_multivariate_correlation_score(X, Y)
    Xc = X - mean(X, 1);
    Yc = Y - mean(Y, 1);
    denomX = sqrt(sum(Xc.^2, 1))';
    denomY = sqrt(sum(Yc.^2, 1));
    denom = denomX * denomY;
    denom(denom < eps) = NaN;
    correlation = (Xc' * Yc) ./ denom;
    correlation(~isfinite(correlation)) = 0;
    score = sqrt(mean(correlation.^2, 2))';
end
