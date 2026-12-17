%% CSP_PSTH_NULL_FROM_RATES Standardize PSTHs and perform corrected inference.
%
% Surrogate PSTHs are standardized leave-one-out. This keeps each surrogate
% peak exchangeable with the observed peak, which is standardized against all
% surrogates. Peaks maximise over time before dataset-wide max-statistic FWER
% correction across neuron x event hypotheses.
%
% Author: Charlotte Bichara

function [observedZ, inference, nullMean, nullStd, nullPeak] = ...
        csp_psth_null_from_rates(observedRate, surrogateRates, alpha)
    arguments
        observedRate double
        surrogateRates double
        alpha (1,1) double {mustBeGreaterThan(alpha, 0), mustBeLessThan(alpha, 1)}
    end

    if ~isequal(size(observedRate), size(surrogateRates, 1:3))
        error('csp_psth_null_from_rates:sizeMismatch', ...
            'OBSERVEDRATE must match the first three SURROGATERATES dimensions.');
    end
    nShuffle = size(surrogateRates, 4);
    if nShuffle < 3
        error('csp_psth_null_from_rates:tooFewSurrogates', ...
            'Leave-one-out null standardization needs at least 3 surrogates.');
    end

    %% standardize the observed PSTH against the full surrogate pool
    nullMean = mean(surrogateRates, 4);
    nullStd = std(surrogateRates, 0, 4);
    safeStd = nullStd;
    safeStd(safeStd < eps) = NaN;
    observedZ = (observedRate - nullMean) ./ safeStd;

    %% standardize each surrogate leave-one-out, against the OTHER surrogates
    % Recomputed from running sums rather than recomputing mean/std per
    % surrogate, so this scales to hundreds of shuffles.
    sumRate = sum(surrogateRates, 4);
    sumSqRate = sum(surrogateRates.^2, 4);
    m = nShuffle - 1;
    nullPeak = nan(size(observedRate, 1), size(observedRate, 2), nShuffle);
    for s = 1:nShuffle
        rate = surrogateRates(:, :, :, s);
        sumOther = sumRate - rate;
        meanOther = sumOther / m;
        ssOther = (sumSqRate - rate.^2) - (sumOther.^2 / m);
        stdOther = sqrt(max(ssOther / (m - 1), 0));
        stdOther(stdOther < eps) = NaN;
        z = (rate - meanOther) ./ stdOther;
        nullPeak(:, :, s) = max(abs(z), [], 3, 'omitnan');
    end

    %% max-statistic FWER-corrected inference from the peak distributions
    observedPeak = max(abs(observedZ), [], 3, 'omitnan');
    inference = csp_psth_null_statistics(observedPeak, nullPeak, alpha);
end
