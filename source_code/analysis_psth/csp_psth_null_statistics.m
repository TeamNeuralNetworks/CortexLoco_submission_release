%% CSP_PSTH_NULL_STATISTICS Raw and max-statistic-corrected permutation inference.
%
% OBSERVEDPEAK is neuron x event. NULLPEAK has the same first two dimensions
% and one surrogate per page. Each peak has already maximised over PSTH time,
% so the dataset-wide maximum on every page additionally controls the family
% across all neuron x event hypotheses while preserving their dependence.
%
% Author: Charlotte Bichara

function stats = csp_psth_null_statistics(observedPeak, nullPeak, alpha)
    arguments
        observedPeak double
        nullPeak double
        alpha (1,1) double {mustBeGreaterThan(alpha, 0), mustBeLessThan(alpha, 1)}
    end

    if size(nullPeak, 1) ~= size(observedPeak, 1) || ...
            size(nullPeak, 2) ~= size(observedPeak, 2)
        error('csp_psth_null_statistics:sizeMismatch', ...
            'The first two NULLPEAK dimensions must match OBSERVEDPEAK.');
    end
    nShuffle = size(nullPeak, 3);
    if nShuffle < 1
        error('csp_psth_null_statistics:noSurrogates', ...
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

    %% corresponding thresholds at alpha, raw (per-cell) and FWER (shared)
    thresholdRaw = local_empirical_threshold(nullPeak, alpha);
    thresholdFwer = local_one_threshold(maxNull(validMax), alpha);

    stats = struct('alpha', alpha, 'family_size', nnz(isfinite(observedPeak)), ...
        'correction', 'max_stat_fwer', 'threshold_raw', thresholdRaw, ...
        'threshold_fwer', repmat(thresholdFwer, size(observedPeak)), ...
        'p_value_raw', pRaw, 'p_value_fwer', pFwer);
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
        threshold = Inf; % the available permutation count cannot resolve alpha
    else
        threshold = values(min(rank, n));
    end
end
