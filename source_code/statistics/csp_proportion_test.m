%% CSP_PROPORTION_TEST Two-proportion chi-square test (1 df), computed by hand as in the manuscript scripts.
%
%   T = csp_proportion_test(n1, N1, n2, N2)
%
% N1 of N1 neurons in one group against N2 of N2 in another. The expected counts
% come from the pooled proportion; no continuity correction. This is the
% manuscript scripts' `chisquare` function; it returns NaN when a pooled count is
% zero (nothing to compare).
%
% OUTPUT  one-row table with chi2 and p_chi2.
%
% Author: Charlotte Bichara

function T = csp_proportion_test(n1, N1, n2, N2)
    arguments
        n1 (1,1) double
        N1 (1,1) double
        n2 (1,1) double
        N2 (1,1) double
    end

    %% expected counts under the pooled proportion
    p0 = (n1 + n2) / (N1 + N2);
    n10 = N1 * p0;
    n20 = N2 * p0;

    %% chi-square statistic over the four cells, and its p-value
    observed = [n1, N1 - n1, n2, N2 - n2];
    expected = [n10, N1 - n10, n20, N2 - n20];
    chi2 = sum((observed - expected).^2 ./ expected);
    T = table(chi2, 1 - chi2cdf(chi2, 1), 'VariableNames', {'chi2', 'p_chi2'});
end
