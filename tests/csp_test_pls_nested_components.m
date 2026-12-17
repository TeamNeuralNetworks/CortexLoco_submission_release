%% CSP_TEST_PLS_NESTED_COMPONENTS The PLS speedup is loss-less, not a shortcut.
%
%   report = csp_test_pls_nested_components()
%
% csp_pls_fit fits ONE plsregress at the maximum component count and
% reconstructs every smaller model by truncation (beta_k = W(:,1:k)*YL(:,1:k)').
% That is what makes tuning over a dozen counts as cheap as tuning over one, and
% it is the reason the analysis runs in seconds. This test proves the
% reconstruction is exact, so the speed does not come from computing less.
%
% Uses small deterministic arrays: no source data or cache is required.
%
% Author: Antoine Valera

function report = csp_test_pls_nested_components()
    checks = {
        'SIMPLS truncation reproduces the fresh k-component fit', @local_truncation_identity
        'fixed-count csp_pls_fit equals a per-fold plsregress reference', @local_fixed_count_matches
        'nested tuning equals a fresh-fit-per-candidate reference', @local_tuning_matches
        'nested tuning can select the intercept-only model', @local_null_model_selected
        };

    passed = false(size(checks, 1), 1);
    message = repmat({''}, size(checks, 1), 1);
    for i = 1:size(checks, 1)
        try
            passed(i) = checks{i, 2}();
        catch err
            message{i} = err.message;
        end
    end

    report = table(checks(:, 1), passed, message, ...
        'VariableNames', {'check', 'passed', 'message'});
    fprintf('\n=== csp_test_pls_nested_components ===\n');
    disp(report);
    if ~all(passed)
        error('csp_test_pls_nested_components:failed', ...
            '%d/%d nested-component checks failed.', nnz(~passed), numel(passed));
    end
end

%% LOCAL_TRUNCATION_IDENTITY beta from a kmax fit, truncated, equals a fresh k fit.
function passed = local_truncation_identity()
    stream = RandStream('twister', 'Seed', 11);
    T = 220; N = 9;
    X = randn(stream, T, N);
    Y = X * (randn(stream, N, 1) .* (rand(stream, N, 1) > 0.4)) + 0.3 * randn(stream, T, 1);

    mu = mean(X, 1); sg = std(X, 0, 1); sg(sg < eps) = 1;
    Xz = (X - mu) ./ sg;

    kmax = 7;
    [~, YLmax, ~, ~, ~, ~, ~, statsMax] = plsregress(Xz, Y, kmax);

    worst = 0;
    for k = 1:kmax
        [~, ~, ~, ~, betaFull] = plsregress(Xz, Y, k);
        betaFresh = betaFull(2:end, :);
        betaTrunc = statsMax.W(:, 1:k) * YLmax(:, 1:k)';
        worst = max(worst, max(abs(betaFresh(:) - betaTrunc(:))));
    end
    passed = worst < 1e-9;
end

%% LOCAL_FIXED_COUNT_MATCHES End-to-end fixed-count fit equals a manual reference.
function passed = local_fixed_count_matches()
    stream = RandStream('twister', 'Seed', 23);
    nPerFold = 40;
    foldIndex = repelem((1:5)', nPerFold);
    T = numel(foldIndex); N = 6;
    X = randn(stream, T, N);
    Y = X * [1.2; -0.7; 0.5; 0; 0.3; 0] + 0.25 * randn(stream, T, 1);

    k = 3;
    evFast = csp_pls_fit(X, Y, foldIndex, -k);      % negative -> fixed count, no tuning
    evRef = local_manual_fixed(X, Y, foldIndex, k);
    passed = abs(evFast - evRef) < 1e-9;
end

%% LOCAL_TUNING_MATCHES The fast nested tuner equals a fresh-fit-per-candidate one.
function passed = local_tuning_matches()
    stream = RandStream('twister', 'Seed', 31);
    nPerFold = 45;
    foldIndex = repelem((1:5)', nPerFold);
    T = numel(foldIndex); N = 7;
    X = randn(stream, T, N);
    Y = X * [1.5; -0.9; 0.4; 0.2; 0; 0; 0] + 0.3 * randn(stream, T, 1);

    maxComp = 5;
    evFast = csp_pls_fit(X, Y, foldIndex, maxComp, 'argmax');
    evRef = local_manual_tuned(X, Y, foldIndex, maxComp);
    passed = abs(evFast - evRef) < 1e-9;
end

%% LOCAL_NULL_MODEL_SELECTED Pure noise may select the zero-component baseline.
function passed = local_null_model_selected()
    stream = RandStream('twister', 'Seed', 41);
    foldIndex = repelem((1:5)', 60);
    X = randn(stream, numel(foldIndex), 20);
    Y = randn(stream, numel(foldIndex), 1);
    [~, predicted, nComp, curve] = csp_pls_fit(X, Y, foldIndex, 8, 'one_se');
    passed = all(nComp == 0) && numel(curve) == 9 && all(isfinite(predicted));
end

%% LOCAL_MANUAL_FIXED Reference implementation: fresh plsregress per outer fold, fixed k.
function ev = local_manual_fixed(X, Y, foldIndex, k)
    folds = unique(foldIndex);
    predicted = nan(size(Y));
    for f = 1:numel(folds)
        test = foldIndex == folds(f);
        train = ~test;
        predicted(test) = local_fresh_predict(X(train, :), Y(train), X(test, :), k);
    end
    ev = csp_explained_variance(Y, predicted);
end

%% LOCAL_MANUAL_TUNED Mirror csp_pls_fit's argmax nested CV with fresh fits.
function ev = local_manual_tuned(X, Y, foldIndex, maxComp)
    folds = unique(foldIndex);
    predicted = nan(size(Y));
    for f = 1:numel(folds)
        outer = folds(f);
        test = foldIndex == outer;
        train = ~test;

        innerFolds = folds(folds ~= outer);
        scores = nan(numel(innerFolds), maxComp + 1);
        for g = 1:numel(innerFolds)
            innerTest = foldIndex == innerFolds(g);
            innerTrain = foldIndex ~= innerFolds(g) & foldIndex ~= outer;
            baseline = repmat(mean(Y(innerTrain)), sum(innerTest), 1);
            scores(g, 1) = csp_explained_variance(Y(innerTest), baseline);
            k = min([maxComp, size(X, 2), sum(innerTrain) - 1]);
            for c = 1:k
                pred = local_fresh_predict(X(innerTrain, :), Y(innerTrain), X(innerTest, :), c);
                scores(g, c + 1) = mean(csp_explained_variance(Y(innerTest), pred), 'omitnan');
            end
        end
        curve = mean(scores, 1, 'omitnan');
        [~, nc] = max(curve);
        nc = nc - 1;
        nc = min([nc, size(X, 2), sum(train) - 1]);
        if nc == 0
            predicted(test) = mean(Y(train));
        else
            predicted(test) = local_fresh_predict(X(train, :), Y(train), X(test, :), nc);
        end
    end
    ev = csp_explained_variance(Y, predicted);
end

%% LOCAL_FRESH_PREDICT A held-out prediction from a from-scratch plsregress fit at k components.
function pred = local_fresh_predict(Xtrain, Ytrain, Xtest, k)
    mu = mean(Xtrain, 1); sg = std(Xtrain, 0, 1); sg(sg < eps) = 1;
    Xz = (Xtrain - mu) ./ sg;
    [~, ~, ~, ~, betaFull] = plsregress(Xz, Ytrain, k);
    Xtz = (Xtest - mu) ./ sg;
    pred = [ones(size(Xtz, 1), 1), Xtz] * betaFull;
end
