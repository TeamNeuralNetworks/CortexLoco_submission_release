%% CSP_PLS_NULL_STATISTICS Raw and max-statistic-corrected permutation inference.
%
%   stats = csp_pls_null_statistics(observedPeak, nullPeak, 0.05)
%
% OBSERVEDPEAK is neuron x behaviour. NULLPEAK has the same first two
% dimensions and one surrogate per page. The maximum statistic on each page
% defines a joint null across every neuron x behaviour hypothesis in this
% dataset, providing strong single-step family-wise error control while
% retaining the dependence present in the shared surrogates.
%
% Author: Antoine Valera

function stats = csp_pls_null_statistics(observedPeak, nullPeak, alpha, correction)
    arguments
        observedPeak double
        nullPeak double
        alpha (1,1) double {mustBeGreaterThan(alpha, 0), mustBeLessThan(alpha, 1)}
        correction (1,:) char {mustBeMember(correction, {'max_stat_fwer', 'none'})} = 'max_stat_fwer'
    end

    if size(nullPeak, 1) ~= size(observedPeak, 1) || ...
            size(nullPeak, 2) ~= size(observedPeak, 2)
        error('csp_pls_null_statistics:sizeMismatch', ...
            'The first two NULLPEAK dimensions must match OBSERVEDPEAK.');
    end

    nShuffle = size(nullPeak, 3);
    if nShuffle < 1
        error('csp_pls_null_statistics:noSurrogates', ...
            'At least one surrogate is required.');
    end

    %% raw (uncorrected) per-cell p-values
    validNull = isfinite(nullPeak);
    nRaw = sum(validNull, 3);
    rawExceed = sum(validNull & nullPeak >= observedPeak, 3);
    pRaw = (1 + rawExceed) ./ (1 + nRaw);
    pRaw(~isfinite(observedPeak) | nRaw == 0) = NaN;

    %% max-statistic FWER-corrected p-values: one joint null across every cell
    nullByShuffle = reshape(nullPeak, [], nShuffle);
    maxNull = max(nullByShuffle, [], 1, 'omitnan');
    validMax = isfinite(maxNull);
    nMax = nnz(validMax);
    pFwer = nan(size(observedPeak));
    if nMax > 0
        for i = 1:numel(observedPeak)
            if isfinite(observedPeak(i))
                pFwer(i) = (1 + sum(maxNull(validMax) >= observedPeak(i))) / (1 + nMax);
            end
        end
    end

    %% corresponding EV thresholds at alpha, raw (per-cell) and FWER (shared)
    thresholdRaw = local_empirical_threshold(nullPeak, alpha);
    thresholdFwer = repmat(local_one_threshold(maxNull(validMax), alpha), size(observedPeak));

    switch correction
        case 'max_stat_fwer'
            threshold = thresholdFwer;
            pValue = pFwer;
        case 'none'
            threshold = thresholdRaw;
            pValue = pRaw;
    end

    stats = struct();
    stats.alpha = alpha;
    stats.family_size = nnz(isfinite(observedPeak));
    stats.correction = correction;
    stats.threshold = threshold;
    stats.p_value = pValue;
    stats.threshold_raw = thresholdRaw;
    stats.threshold_fwer = thresholdFwer;
    stats.p_value_raw = pRaw;
    stats.p_value_fwer = pFwer;
end

%% LOCAL_EMPIRICAL_THRESHOLD Per-cell empirical alpha threshold from that cell's own surrogates.
function threshold = local_empirical_threshold(nullPeak, alpha)
    nShuffle = size(nullPeak, 3);
    flat = reshape(nullPeak, [], nShuffle);
    out = nan(size(flat, 1), 1);
    for i = 1:size(flat, 1)
        out(i) = local_one_threshold(flat(i, :), alpha);
    end
    threshold = reshape(out, size(nullPeak, 1), size(nullPeak, 2));
end

%% LOCAL_ONE_THRESHOLD Exact boundary for the plus-one p-value with a strict p < alpha decision.
function threshold = local_one_threshold(values, alpha)
    values = sort(values(isfinite(values)), 'descend');
    n = numel(values);
    rank = ceil(alpha * (n + 1) - 1);
    if n == 0
        threshold = NaN;
    elseif rank < 1
        threshold = Inf;
    else
        threshold = values(min(rank, n));
    end
end
