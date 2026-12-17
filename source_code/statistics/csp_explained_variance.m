%% CSP_EXPLAINED_VARIANCE Held-out explained variance, as a fraction.
%
%   ev = csp_explained_variance(y, yhat)        % column vector or matrix
%
%   ev = 1 - SSE / SST,  with SST taken about the mean of the OBSERVED values.
%
% For a matrix input, EV is computed per column and returned as a row vector.
%
% Can be negative: a model that predicts held-out data worse than the observed
% mean scores below zero. That is meaningful, not a bug, so it is not clamped.
% A column returns NaN only if fewer than two finite observation/prediction
% pairs remain, or if the paired observations have no variance. Missing rows on
% either side are excluded pairwise from both SSE and SST; one local NaN does
% not invalidate the whole column.
%
% Author: Antoine Valera

function ev = csp_explained_variance(observed, predicted)
    arguments
        observed double
        predicted double
    end

    if ~isequal(size(observed), size(predicted))
        error('csp_explained_variance:sizeMismatch', ...
            'observed is %s but predicted is %s.', ...
            mat2str(size(observed)), mat2str(size(predicted)));
    end

    %% pair up finite observation/prediction rows; NaN out the rest
    finitePair = isfinite(observed) & isfinite(predicted);
    observedPaired = observed;
    predictedPaired = predicted;
    observedPaired(~finitePair) = NaN;
    predictedPaired(~finitePair) = NaN;

    %% 1 - SSE/SST per column, over the paired rows only
    residual = observedPaired - predictedPaired;
    sse = sum(residual.^2, 1, 'omitnan');
    centre = mean(observedPaired, 1, 'omitnan');
    sst = sum((observedPaired - centre).^2, 1, 'omitnan');

    ev = 1 - sse ./ sst;
    ev(sum(finitePair, 1) < 2 | sst <= eps) = NaN;
end
