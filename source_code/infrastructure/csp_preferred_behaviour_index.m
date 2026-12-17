%% CSP_PREFERRED_BEHAVIOUR_INDEX Choose the raw and significance-aware preferred behaviour index.
%
%   rawIdx = csp_preferred_behaviour_index(score)
%   [rawIdx, chosenIdx] = csp_preferred_behaviour_index(score, sig)
%
% SCORE is one row per neuron and one column per behaviour. RAWIDX is the
% plain argmax over the finite scores in each row. CHOSENIDX keeps RAWIDX for
% rows with no significant behaviour and otherwise switches to the
% highest-scoring significant behaviour in that row, so predictor-facing
% figures and exports stay attached to a behaviour that actually cleared the
% null without leaving non-predictive rows unlabeled.
%
% Ties keep MATLAB's first-maximum rule, so the result is deterministic. NaN
% scores are ignored; a row with no finite score returns NaN.
%
% Author: Charlotte Bichara, Antoine Valera

function [rawIdx, chosenIdx] = csp_preferred_behaviour_index(score, sig)
    arguments
        score double
        sig = []
    end

    if isempty(sig)
        sig = true(size(score));
    end
    if ~isequal(size(score), size(sig))
        error('csp_preferred_behaviour_index:sizeMismatch', ...
            'score and sig must have the same size, got %s and %s.', ...
            mat2str(size(score)), mat2str(size(sig)));
    end
    sig = logical(sig);

    wasVector = isvector(score);
    if wasVector
        score = reshape(score, 1, []);
        sig = reshape(sig, 1, []);
    end

    nRows = size(score, 1);
    rawIdx = nan(nRows, 1);
    chosenIdx = nan(nRows, 1);
    for row = 1:nRows
        rawIdx(row) = local_argmax(score(row, :), true(1, size(score, 2)));
        sigIdx = local_argmax(score(row, :), sig(row, :));
        if isfinite(sigIdx)
            chosenIdx(row) = sigIdx;
        else
            chosenIdx(row) = rawIdx(row);
        end
    end

    if wasVector
        rawIdx = rawIdx(1);
        chosenIdx = chosenIdx(1);
    end
end

%% LOCAL_ARGMAX First finite maximum among the masked entries, or NaN if none exist.
function idx = local_argmax(values, mask)
    keep = isfinite(values) & mask;
    if ~any(keep)
        idx = NaN;
        return
    end

    candidates = find(keep);
    [~, bestLocal] = max(values(candidates));
    idx = candidates(bestLocal);
end