%% CSP_CIRCULAR_COMPARE Circular mean, resultant length and common-median test of two angle samples.
%
%   S = csp_circular_compare(alpha1, alpha2)
%
% ALPHA1 and ALPHA2 are angles in radians (for example the preferred phases of
% the phase-locked neurons in two tasks). The common-median test (Fisher 1995) is
% the non-parametric two-sample test for equal circular medians, the circular
% counterpart of a Kruskal-Wallis test; it is a port of circ_cmtest from the
% Circular Statistics Toolbox (P. Berens, 2009), which the manuscript analysis
% called. It is NOT the Mardia-Watson-Wheeler test, although the manuscript
% script's comments use that name.
%
% OUTPUT  struct with
%   .mean_deg   circular mean of each sample, degrees in [0, 360)
%   .R          mean resultant length of each sample
%   .n          sample sizes
%   .statistic_P, .p_value   of the common-median test
%   .small_sample            true when a group has fewer than 10 angles (the test
%                            is then not applicable, as the toolbox warns)
%
% Author: Charlotte Bichara

function S = csp_circular_compare(alpha1, alpha2)
    arguments
        alpha1 (:,1) double
        alpha2 (:,1) double
    end

    %% per-sample summaries
    samples = {alpha1, alpha2};
    meanDeg = zeros(1, 2); resultant = zeros(1, 2); n = zeros(1, 2);
    for k = 1:2
        meanDeg(k) = rad2deg(mod(local_circ_mean(samples{k}), 2*pi));
        resultant(k) = abs(sum(exp(1i * samples{k}))) / numel(samples{k});
        n(k) = numel(samples{k});
    end

    %% common-median test
    [p, P, small] = local_common_median_test(alpha1, alpha2);

    S = struct('mean_deg', meanDeg, 'R', resultant, 'n', n, ...
        'statistic_P', P, 'p_value', p, 'small_sample', small);
end

%% LOCAL_CIRC_MEAN Mean direction of angles in radians.
function mu = local_circ_mean(alpha)
    mu = angle(sum(exp(1i * alpha(:))));
end

%% LOCAL_CIRC_DIST Signed circular difference x - y, wrapped to [-pi, pi].
function r = local_circ_dist(x, y)
    r = angle(exp(1i * x) ./ exp(1i * y));
end

%% LOCAL_CIRC_MEDIAN Median direction of angles in radians (Zar 26.6), as the circular statistics toolbox computes it.
function md = local_circ_median(alpha)
    beta = mod(alpha(:), 2*pi);
    n = numel(beta);

    %% pairwise signed circular differences, and how many fall on each side
    dd = angle(exp(1i * beta) ./ exp(1i * beta'));
    m1 = sum(dd >= 0, 1);
    m2 = sum(dd <= 0, 1);
    dm = abs(m1 - m2);

    %% the sample point(s) that split the sample most evenly
    if mod(n, 2) == 1
        [~, idx] = min(dm);
    else
        idx = find(dm == min(dm), 2);
    end
    md = local_circ_mean(beta(idx));

    %% keep the median on the side of the mean
    d1 = abs(local_circ_dist(local_circ_mean(beta), md));
    d2 = abs(local_circ_dist(local_circ_mean(beta), md + pi));
    if d1 > d2
        md = mod(md + pi, 2*pi);
    end
end

%% LOCAL_COMMON_MEDIAN_TEST Circular common-median test of two samples (Fisher 1995), as circ_cmtest.
function [p, P, smallSample] = local_common_median_test(a1, a2)
    alpha = [a1(:); a2(:)];
    idx = [ones(numel(a1), 1); 2 * ones(numel(a2), 1)];
    s = 2;
    N = numel(alpha);

    %% median of the pooled sample, and the count of each group below it
    med = local_circ_median(alpha);
    n = zeros(s, 1); m = zeros(s, 1);
    for t = 1:s
        sel = idx == t;
        n(t) = sum(sel);
        m(t) = sum(local_circ_dist(alpha(sel), med) < 0);
    end
    smallSample = any(n < 10);

    %% test statistic and its chi-square p-value
    M = sum(m);
    P = (N^2 / (M * (N - M))) * sum(m.^2 ./ n) - N * M / (N - M);
    p = 1 - chi2cdf(P, s - 1);
end
