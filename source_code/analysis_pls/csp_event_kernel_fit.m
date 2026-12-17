%% CSP_EVENT_KERNEL_FIT Cross-validated kernel fit and its variance partition.
%
%   fit = csp_event_kernel_fit(Z, R, blockOf, foldIndex, trialId, params)
%   fit = csp_event_kernel_fit(..., lambdaIndex)   % reuse a chosen lambda
%
% Z is rows x (B*L), R is rows x N, both already restricted to the analysis
% rows. Every neuron is fitted against the SAME predictor matrix, so the
% expensive quantities -- the Gram matrix and its factorisation -- are computed
% once per (fold, model, lambda) and shared across neurons.
%
% WHAT IT RETURNS, AND WHY THOSE THREE NUMBERS
%   .ev_full   N x 1   held-out R2 of the model with all B channels.
%                      "Is this neuron coupled to the step cycle at all?"
%   .ev_drop   N x B   held-out R2 with channel b removed.
%   .unique_ev N x B   ev_full - ev_drop. What ONLY channel b can explain,
%                      computed where the collinearity actually lives -- among
%                      the predictors -- rather than by editing a regressor.
%   .ev_single N x B   held-out R2 of channel b alone. The gross association,
%                      inflated by the shared rhythm exactly as a raw PLS EV is.
%   .shared_ev N x 1   ev_full - sum(unique_ev, 2). Variance the four channels
%                      explain jointly and none of them owns. When this
%                      dominates, the honest answer is that this gait is too
%                      regular to attribute the neuron to one event -- and that
%                      is a result, not a failure of the fit.
%
% TRIAL IS A NUISANCE FACTOR, AND IT IS PARTIALLED OUT FIRST
% A neuron's mean rate drifts between source trials for reasons that have
% nothing to do with the step cycle. Left in, that drift is variance the events
% cannot explain and, worse, variance whose level in a held-out trial is
% unknowable from the training trials -- so the model scores WORSE than the
% observed mean and every R2 comes out negative regardless of how well the
% neuron is locked.
%
% Each trial therefore contributes its own intercept. Following
% Frisch-Waugh-Lovell, that is done by removing every trial's own mean from BOTH
% the response and the predictors before fitting, which is equivalent to
% including one unpenalised indicator column per trial. What the model is then
% asked to explain is modulation WITHIN a trial, and every R2 reported here is a
% fraction of within-trial variance. Removing a test trial's own mean does use
% that trial, but it removes one scalar per trial and can only subtract a
% constant -- it cannot manufacture temporal structure.
%
% REGULARIZATION
% One penalty matrix, a second-difference smoothness term plus a small ridge,
% scaled by trace(G)/P so a lambda means the same thing regardless of firing
% rate or event count. Lambda is tuned per neuron by inner CV on the FULL model
% inside each outer training fold, then reused unchanged for that neuron's
% drop-one and single-channel refits. Letting a submodel retune would let it
% win on regularisation rather than on content, which shows up as negative
% unique variance and is not interpretable.
%
% Negative unique variance can still occur through ordinary held-out noise. It
% is not clipped: a partition that only ever reports non-negative numbers has
% been censored and no longer sums to ev_full.
%
% Author: Antoine Valera

function fit = csp_event_kernel_fit(Z, R, blockOf, foldIndex, trialId, params, lambdaIndex)
    arguments
        Z double
        R double
        blockOf (1,:) double
        foldIndex (:,1) double
        trialId (:,1) double
        params struct
        lambdaIndex double = []
    end

    [nRows, P] = size(Z);
    N = size(R, 2);
    B = max(blockOf);
    L = P / B;
    lambdaGrid = params.lambda_grid(:)';

    if size(R, 1) ~= nRows || numel(foldIndex) ~= nRows || numel(trialId) ~= nRows
        error('csp_event_kernel_fit:sizeMismatch', ...
            'Z, R, foldIndex and trialId must agree on row count.');
    end

    Pen = local_penalty(B, L, params.smoothness_penalty, params.ridge_ratio);

    %% partial out the trial fixed effect before anything else
    % Both sides lose their per-trial mean, so what follows concerns within-trial
    % modulation only and no model can be penalised for a rate drift it was never
    % given the information to predict.
    trialMean = local_group_means(R, trialId);
    R = R - trialMean;
    Z = Z - local_group_means(Z, trialId);

    %% accumulators for the held-out predictions of every model we score
    predFull   = nan(nRows, N);
    predDrop   = nan(nRows, N, B);
    predSingle = nan(nRows, N, B);

    folds = unique(foldIndex(foldIndex > 0))';
    betaSum = zeros(P, N);
    betaCount = 0;
    chosen = nan(N, numel(folds));

    %% one outer fold at a time: tune, fit, predict the held-out trials
    for fi = 1:numel(folds)
        test = foldIndex == folds(fi);
        train = ~test & foldIndex > 0;
        if ~any(train) || ~any(test); continue; end

        % Centre on the training rows only. Fitting without an intercept on
        % centred data is equivalent to an unpenalised intercept, which is what
        % we want: the mean rate must never be shrunk toward zero.
        Ztr = Z(train, :);
        Rtr = R(train, :);
        muZ = mean(Ztr, 1);
        muR = mean(Rtr, 1);
        Zc = Ztr - muZ;
        Rc = Rtr - muR;

        G = Zc' * Zc;
        C = Zc' * Rc;
        Zte = Z(test, :) - muZ;

        %% choose lambda per neuron, unless the caller supplied one
        if isempty(lambdaIndex)
            bestK = local_tune_lambda(Ztr, Rtr, trialId(train), Pen, ...
                lambdaGrid, params.n_inner_folds);
        else
            bestK = lambdaIndex(:, fi)';
        end
        chosen(:, fi) = bestK(:);

        %% full model: all B channels compete for the same response
        betaFull = local_solve(G, C, Pen, lambdaGrid, bestK, true(1, P));
        predFull(test, :) = muR + Zte * betaFull;
        betaSum = betaSum + betaFull;
        betaCount = betaCount + 1;

        %% drop-one and single-channel refits, on the same lambda per neuron
        for b = 1:B
            dropCols = blockOf ~= b;
            betaDrop = local_solve(G, C, Pen, lambdaGrid, bestK, dropCols);
            predDrop(test, :, b) = muR + Zte(:, dropCols) * betaDrop;

            keepCols = blockOf == b;
            betaOne = local_solve(G, C, Pen, lambdaGrid, bestK, keepCols);
            predSingle(test, :, b) = muR + Zte(:, keepCols) * betaOne;
        end
    end

    %% score every model on the pooled held-out predictions
    evFull = csp_explained_variance(R, predFull)';
    evDrop = nan(N, B);
    evSingle = nan(N, B);
    for b = 1:B
        evDrop(:, b) = csp_explained_variance(R, predDrop(:, :, b))';
        evSingle(:, b) = csp_explained_variance(R, predSingle(:, :, b))';
    end

    uniqueEv = evFull - evDrop;
    sharedEv = evFull - sum(uniqueEv, 2);

    %% fold-averaged kernels, reshaped to neuron x behaviour x tap
    kernels = nan(N, B, L);
    if betaCount > 0
        betaMean = betaSum / betaCount;
        kernels = permute(reshape(betaMean, L, B, N), [3 2 1]);
    end

    fit = struct();
    fit.ev_full      = evFull;
    fit.ev_drop      = evDrop;
    fit.ev_single    = evSingle;
    fit.unique_ev    = uniqueEv;
    fit.shared_ev    = sharedEv;
    fit.kernels      = kernels;
    fit.predicted    = predFull;
    fit.response     = R;
    fit.trial_mean   = trialMean;
    fit.lambda_index = chosen;
    fit.lambda_grid  = lambdaGrid;
end

%% LOCAL_GROUP_MEANS Each row replaced by the mean of its group, column by column.
%
% Rows with a non-positive group id keep a zero offset: they are never scored, so
% subtracting a mean pooled over unrelated rows would be arbitrary.
function M = local_group_means(A, groupId)
    M = zeros(size(A));
    for g = unique(groupId(groupId > 0))'
        rows = groupId == g;
        M(rows, :) = repmat(mean(A(rows, :), 1), nnz(rows), 1);
    end
end

%% LOCAL_PENALTY Block-diagonal second-difference smoothness plus ridge, one block per channel.
%
% The smoothness term alone leaves a constant and a linear ramp unpenalised in
% every block, and four unpenalised constants are mutually collinear (and
% collinear with the intercept), so the ridge term is what makes the system
% solvable rather than a matter of taste. The result is normalised to unit mean
% diagonal so lambda is comparable across tap counts.
function Pen = local_penalty(B, L, smoothness, ridgeRatio)
    if L >= 3
        D = zeros(L - 2, L);
        for i = 1:L - 2
            D(i, i:i+2) = [1 -2 1];
        end
        S = D' * D;
        % Normalise the curvature term to unit mean diagonal FIRST. Raw D'D has a
        % diagonal of 6 at interior taps, so combining it with the identity
        % directly would leave the ridge worth a few percent whatever ratio the
        % caller asked for, and the amplitude of the near-degenerate oscillatory
        % directions essentially unpenalised.
        S = S / mean(diag(S));
    else
        S = zeros(L);
    end

    block = smoothness * S + ridgeRatio * eye(L);
    Pen = kron(eye(B), block);          % channel-major, matching the column order
    Pen = Pen * (B * L) / trace(Pen);
end

%% LOCAL_SOLVE Ridge solution on a column subset, grouped by the lambda each neuron chose.
%
% Neurons sharing a lambda share one factorisation, so the cost is set by the
% number of DISTINCT lambdas in the fold rather than by the neuron count.
function beta = local_solve(G, C, Pen, lambdaGrid, bestK, cols)
    Gs = G(cols, cols);
    Cs = C(cols, :);
    Ps = Pen(cols, cols);
    scale = trace(Gs) / size(Gs, 1);

    beta = zeros(size(Gs, 1), size(Cs, 2));
    for k = unique(bestK(isfinite(bestK)))
        neurons = bestK == k;
        beta(:, neurons) = (Gs + lambdaGrid(k) * scale * Ps) \ Cs(:, neurons);
    end
end

%% LOCAL_TUNE_LAMBDA Inner grouped CV over the lambda grid, one winner per neuron.
%
% The inner split regroups the TRAINING trials only, so the outer test trials
% never influence which lambda is used to predict them. If the training set has
% too few trials to split, the grid's midpoint is used and reported as such.
function bestK = local_tune_lambda(Ztr, Rtr, trialTrain, Pen, lambdaGrid, nInner)
    N = size(Rtr, 2);
    nLambda = numel(lambdaGrid);

    if numel(unique(trialTrain(trialTrain > 0))) < 2
        bestK = repmat(ceil(nLambda / 2), 1, N);
        return
    end

    innerFold = csp_group_cv(trialTrain, nInner);
    predInner = nan(size(Rtr, 1), N, nLambda);

    for g = unique(innerFold(innerFold > 0))'
        itest = innerFold == g;
        itrain = ~itest & innerFold > 0;
        if ~any(itrain) || ~any(itest); continue; end

        Zi = Ztr(itrain, :);
        Ri = Rtr(itrain, :);
        mZ = mean(Zi, 1);
        mR = mean(Ri, 1);
        Zic = Zi - mZ;
        Gi = Zic' * Zic;
        Ci = Zic' * (Ri - mR);
        scale = trace(Gi) / size(Gi, 1);
        Zit = Ztr(itest, :) - mZ;

        for k = 1:nLambda
            beta = (Gi + lambdaGrid(k) * scale * Pen) \ Ci;
            predInner(itest, :, k) = mR + Zit * beta;
        end
    end

    %% score each lambda on the rows the inner split actually covered
    scored = any(isfinite(predInner(:, :, 1)), 2);
    evInner = nan(nLambda, N);
    for k = 1:nLambda
        evInner(k, :) = csp_explained_variance(Rtr(scored, :), predInner(scored, :, k));
    end

    [~, bestK] = max(evInner, [], 1, 'omitnan');
    bestK(all(~isfinite(evInner), 1)) = ceil(nLambda / 2);
end
