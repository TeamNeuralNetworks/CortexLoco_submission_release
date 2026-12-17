%% CSP_PLS_FIT Cross-validated PLS regression with the component count tuned on train.
%
%   [ev, predicted, nCompByFold, cvCurve] = csp_pls_fit(X, y, foldIndex, 12)
%   [...] = csp_pls_fit(X, y, foldIndex, 12, 'one_se')
%   [...] = csp_pls_fit(X, y, foldIndex, -3)          % fixed at 3, no tuning
%   [...] = csp_pls_fit(X, y, foldIndex, 12, 'argmax', 3) % fit outer fold 3
%
% INPUTS
%   X            T x N predictors
%   Y            T x B targets
%   foldIndex    T x 1 fold assignment (normally step-scaled blocks)
%   nComponents  positive -> tune over 0..nComponents; zero is intercept-only
%                negative -> use exactly abs(nComponents), no tuning
%   rule         'argmax' (default) or 'one_se'
%   outerFolds   outer folds to fit; empty (default) fits every fold. This is
%                useful when the predictor design itself differs by outer fold.
%   scaleY       standardize every response on training-fold statistics before
%                fitting, then transform predictions back (default false).
%                Use true for PLS2 so response units cannot set the components.
%
% OUTPUT
%   ev           1 x B held-out explained variance per target column
%   predicted    T x B out-of-fold predictions
%   nCompByFold  the count chosen in each outer fold
%   cvCurve      (nComponents+1) x 1 score for component counts 0..N,
%                averaged over outer folds -- inspect it when a result surprises
%                you, because it shows whether the data supports more components
%                or the selection rule is what is limiting them
%   diagnostics  optional out-of-fold contribution of every predictor to every
%                response. This is only allocated when a fifth output is asked
%                for and is used for PLS2 lag attribution.
%
% EFFICIENCY
% PLS components are nested: the k-component model uses the first k columns of
% the same decomposition. So each inner split needs ONE fit at the maximum count,
% from which every smaller model is reconstructed as
%
%     beta_k = W(:,1:k) * Yloadings(:,1:k)'
%
% rather than one fit per candidate. Tuning over 12 counts costs what tuning over
% 1 used to.
%
% CHOOSING THE RULE
% 'argmax' takes the count with the best mean inner-CV score. 'one_se' takes the
% smallest count within one standard error of it -- the usual guard against
% tuning on noise. With only a handful of folds the standard error can be large
% and the rule may collapse to the zero-component baseline regardless of
% the data. argmax is therefore the default; inspect cvCurve to see how flat the
% optimum is.
%
% Inner CV reuses the remaining OUTER fold groups, so a CV block is never split.
%
% Predictors are z-scored on TRAIN statistics only.
%
% Author: Antoine Valera

function [ev, predicted, nCompByFold, cvCurve, diagnostics] = csp_pls_fit( ...
        X, Y, foldIndex, nComponents, rule, outerFolds, scaleY)
    arguments
        X double
        Y double
        foldIndex (:,1) double
        nComponents (1,1) double {mustBeInteger, mustBeNonzero}
        rule (1,:) char {mustBeMember(rule, {'argmax', 'one_se'})} = 'argmax'
        outerFolds (1,:) double = []
        scaleY (1,1) logical = false
    end

    %% resolve which outer folds to fit
    allFolds = unique(foldIndex);
    if isempty(outerFolds)
        outerFolds = allFolds(:)';
    else
        outerFolds = unique(outerFolds, 'stable');
        if any(~ismember(outerFolds, allFolds))
            error('csp_pls_fit:unknownOuterFold', ...
                'Every requested outer fold must occur in FOLDINDEX.');
        end
    end

    predicted = nan(size(Y));
    collectContributions = nargout >= 5;
    if collectContributions
        predictorContribution = nan(size(Y, 1), size(X, 2), size(Y, 2));
    else
        predictorContribution = [];
    end
    nCompByFold = nan(1, numel(outerFolds));

    tune = nComponents > 0;
    maxComp = abs(nComponents);
    curveAccum = nan(maxComp + 1, numel(outerFolds));

    if tune && numel(allFolds) < 3
        error('csp_pls_fit:tooFewFolds', ...
            ['Nested component tuning requires at least three grouped folds ' ...
             '(one outer test fold and at least two inner folds); got %d.'], ...
            numel(allFolds));
    end

    %% fit each requested outer fold: tune (if requested), then fit and predict
    for f = 1:numel(outerFolds)
        test = foldIndex == outerFolds(f);
        train = ~test;
        if ~any(train) || ~any(test); continue; end

        if tune
            [nc, curve] = local_tune( ...
                X, Y, foldIndex, allFolds, outerFolds(f), maxComp, rule, scaleY);
            curveAccum(1:numel(curve), f) = curve(:);
        else
            nc = maxComp;
        end

        nc = local_cap(nc, X, train);
        if nc < 0; continue; end
        nCompByFold(f) = nc;

        if nc == 0
            predicted(test, :) = repmat(mean(Y(train, :), 1), sum(test), 1);
            if collectContributions
                predictorContribution(test, :, :) = 0;
            end
        else
            models = local_fit_all_k(X(train, :), Y(train, :), nc, scaleY);
            predicted(test, :) = local_predict(X(test, :), models, nc);
            if collectContributions
                predictorContribution(test, :, :) = ...
                    local_contributions(X(test, :), models, nc);
            end
        end
    end

    cvCurve = mean(curveAccum, 2, 'omitnan');
    scored = ismember(foldIndex, outerFolds);
    ev = csp_explained_variance(Y(scored, :), predicted(scored, :));
    diagnostics = struct('predictor_contribution', predictorContribution, ...
        'responses_scaled_within_fold', scaleY);
end

%% LOCAL_TUNE Inner CV over component counts, one fit per split.
function [nc, curve] = local_tune(X, Y, foldIndex, folds, outerFold, maxComp, rule, scaleY)
    innerFolds = folds(folds ~= outerFold);
    scores = nan(numel(innerFolds), maxComp + 1);

    for g = 1:numel(innerFolds)
        innerTest = foldIndex == innerFolds(g);
        innerTrain = foldIndex ~= innerFolds(g) & foldIndex ~= outerFold;
        if ~any(innerTrain) || ~any(innerTest); continue; end

        baseline = repmat(mean(Y(innerTrain, :), 1), sum(innerTest), 1);
        scores(g, 1) = mean(csp_explained_variance(Y(innerTest, :), baseline), 'omitnan');

        k = local_cap(maxComp, X, innerTrain);
        if k < 1; continue; end

        models = local_fit_all_k(X(innerTrain, :), Y(innerTrain, :), k, scaleY);
        for c = 1:k
            pred = local_predict(X(innerTest, :), models, c);
            scores(g, c + 1) = mean(csp_explained_variance(Y(innerTest, :), pred), 'omitnan');
        end
    end

    curve = mean(scores, 1, 'omitnan')';
    if all(isnan(curve))
        error('csp_pls_fit:noValidInnerFold', ...
            ['No valid inner split remained while tuning outer fold %g. ' ...
             'Component selection cannot be estimated from these folds.'], outerFold);
    end

    [bestScore, bestIdx] = max(curve);
    switch rule
        case 'argmax'
            nc = bestIdx - 1;
        case 'one_se'
            nValid = sum(isfinite(scores(:, bestIdx)));
            if nValid > 1
                se = std(scores(:, bestIdx), 0, 1, 'omitnan') / sqrt(nValid);
            else
                se = 0;
            end
            nc = find(curve >= bestScore - se, 1, 'first') - 1;
    end
end

%% LOCAL_FIT_ALL_K One PLS fit; every k <= maxComp reconstructed from it.
function models = local_fit_all_k(Xtrain, Ytrain, maxComp, scaleY)
    mu = mean(Xtrain, 1);
    sigma = std(Xtrain, 0, 1);
    sigma(sigma < eps) = 1;
    Xz = (Xtrain - mu) ./ sigma;

    muY = mean(Ytrain, 1);
    sigmaY = ones(1, size(Ytrain, 2));
    if scaleY
        sigmaY = std(Ytrain, 0, 1);
        sigmaY(sigmaY < eps) = 1;
    end
    Yz = (Ytrain - muY) ./ sigmaY;
    [~, YL, ~, ~, ~, ~, ~, stats] = plsregress(Xz, Yz, maxComp);

    models = struct('mu', mu, 'sigma', sigma, 'W', stats.W, 'YL', YL, ...
        'muY', muY, 'sigmaY', sigmaY);
end

%% LOCAL_PREDICT Coefficients of the k-component model, from the nested fit.
function pred = local_predict(Xtest, models, k)
    beta = models.W(:, 1:k) * models.YL(:, 1:k)';
    Xz = (Xtest - models.mu) ./ models.sigma;
    pred = (Xz * beta) .* models.sigmaY + models.muY;
end

%% LOCAL_CONTRIBUTIONS Held-out response contribution of each standardized predictor.
function contribution = local_contributions(Xtest, models, k)
    beta = models.W(:, 1:k) * models.YL(:, 1:k)';
    Xz = (Xtest - models.mu) ./ models.sigma;
    contribution = Xz .* reshape(beta, 1, size(beta, 1), size(beta, 2));
    contribution = contribution .* reshape(models.sigmaY, 1, 1, []);
end

%% LOCAL_CAP PLS cannot use more components than the data supports.
function nc = local_cap(nc, X, train)
    nc = min([nc, size(X, 2), sum(train) - 1]);
end
