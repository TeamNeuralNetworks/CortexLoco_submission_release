%% CSP_COMPARE_RELIABILITY Group comparisons of event-locking reliability and firing-rate change.
%
%   out = csp_compare_reliability(T)
%   out = csp_compare_reliability(T, 'min_first_steps', 4, 'equivalence_margin', 10)
%
% T is a table in the reference-table layout (one row per neuron) carrying the
% reliability columns written from csp_run_reliability: Behavior,
% NumFirstStep, PSTH_onset_raw_best_behavior, PSTH_onset_sig_global,
% reliabilityRatio_of_best, reliabilityRatioFS_of_best, deltaWindow_of_best,
% deltaWindowFS_of_best, FR_all and optotagging.
%
% Every test follows one rule: Lilliefors normality check (a group with fewer
% than 4 values counts as non-normal), then unpaired t-test if both groups pass
% and Wilcoxon rank-sum otherwise; paired comparisons gate on the differences
% (paired t-test or signed-rank). Right-vs-left comparisons are one-tailed
% (right > left) within a condition, everything else is two-tailed, including
% the pooled right-vs-left first-step test.
%
% Neurons are the globally significant event-locked ones (best event). Groups are
% 1 right swing, 2 right stance, 3 left swing, 4 left stance, from the best
% event. Only neurons with at least min_first_steps first steps enter a
% comparison against a first-step measure.
%
% Outputs (all tables are tidy, nothing is printed or plotted):
%   .summary       Metric, Comparison, Test, StatName, p, Significant, Median_X, Median_Y
%   .equivalence   paired TOST (+/- margin) and JZS Bayes factor, reliability vs first-step
%   .counts        share of right-hindlimb neurons above threshold, share that drop on first steps
%   .neurons       the per-neuron values every comparison was drawn from
%
% The first-best vs second-best analyses of the original script are not part of
% the manuscript and are not ported.
%
% Author: Charlotte Bichara

function out = csp_compare_reliability(T, opts)
    arguments
        T table
        opts.min_first_steps (1,1) double = 1          % first-step comparisons need more than this many
        opts.min_first_steps_pooled (1,1) double = 4   % same, for the pooled right-vs-left first-step test
        opts.equivalence_margin (1,1) double = 10      % TOST margin, in reliability points (%)
        opts.threshold (1,1) double = 50               % "high reliability" cut-off (%)
        opts.optotagged_only (1,1) logical = false     % restrict to optotagged neurons
    end

    %% validate inputs
    required = {'Behavior', 'NumFirstStep', 'PSTH_onset_raw_best_behavior', ...
        'PSTH_onset_sig_global', ...
        'reliabilityRatio_of_best', 'reliabilityRatioFS_of_best', ...
        'deltaWindow_of_best', 'deltaWindowFS_of_best', 'FR_all', 'optotagging'};
    missing = required(~ismember(required, T.Properties.VariableNames));
    if ~isempty(missing)
        error('csp_compare_reliability:missingColumns', ...
            'Missing table column(s): %s', strjoin(missing, ', '));
    end
    if opts.optotagged_only
        T = T(arrayfun(@(r) local_scalar(T.optotagging(r)) == 1, 1:height(T)), :);
    end

    %% decide whether to run the tests
    % optotagged-only with a 4-first-step floor leaves too few neurons to test
    runTests = ~(opts.optotagged_only && opts.min_first_steps >= 4);

    %% build one row per significant event-locked neuron
    N = local_neuron_table(T, opts.min_first_steps);

    %% reliability (best event), all significant neurons
    summary = local_empty_summary();
    if runTests
        summary = local_standard(summary, 'Reliability ratio (%)', N, N.rel);
    end

    %% reliability on first steps, neurons with enough first steps
    inFS = N.fs_included;
    if runTests
        summary = local_standard(summary, 'Reliability ratio FS (%)', N(inFS, :), N.relFS(inFS));
    end

    %% pooled right vs left first-step reliability across both conditions
    pooledKeep = isfinite(N.relFS) & isfinite(N.nFS) & N.nFS >= opts.min_first_steps_pooled;
    rightSide = ismember(N.group, [1 2]);
    if runTests
        summary = local_add(summary, 'Reliability first step (%)', 'Pooled: Right vs Left', ...
            N.relFS(pooledKeep & rightSide), N.relFS(pooledKeep & ~rightSide), 'both');
    end

    %% mean firing rate
    if runTests && any(isfinite(N.meanFR))
        summary = local_standard(summary, 'Mean firing rate (Hz)', N, N.meanFR);
    end

    %% mean delta firing rate (all sign-filtered steps)
    if runTests && any(isfinite(N.meanDelta))
        summary = local_standard(summary, 'Mean positive delta', N, N.meanDelta);
    end

    %% paired reliability vs first-step reliability, per condition and limb
    equivalence = local_empty_equivalence();
    pairedX = cell(1, 2);
    pairedY = cell(1, 2);
    pairedGroup = cell(1, 2);
    conditionNames = {'Catwalk', 'Ladder'};
    for c = 1:2
        pick = inFS & N.condition == c & isfinite(N.rel) & isfinite(N.relFS);
        pairedX{c} = N.rel(pick);
        pairedY{c} = N.relFS(pick);
        pairedGroup{c} = N.group(pick);
        if runTests
            summary = local_paired(summary, 'Reliability vs Reliability FS', ...
                pairedX{c}, pairedY{c}, pairedGroup{c}, conditionNames{c});
        end
    end

    %% equivalence of reliability and first-step reliability
    if runTests
        sideNames = {'Right', 'Left'};
        sideGroups = {[1 2], [3 4]};
        for c = 1:2
            for s = 1:2
                pick = ismember(pairedGroup{c}, sideGroups{s});
                equivalence = local_equivalence(equivalence, ...
                    sprintf('%s %s: Rel vs RelFS', conditionNames{c}, sideNames{s}), ...
                    pairedX{c}(pick), pairedY{c}(pick), opts.equivalence_margin);
            end
        end
        % catwalk and ladder pooled, limbs kept apart
        for s = 1:2
            pooledX = []; pooledY = [];
            for c = 1:2
                pick = ismember(pairedGroup{c}, sideGroups{s});
                pooledX = [pooledX; pairedX{c}(pick)]; %#ok<AGROW>
                pooledY = [pooledY; pairedY{c}(pick)]; %#ok<AGROW>
            end
            equivalence = local_equivalence(equivalence, ...
                sprintf('Catwalk + Ladder %s: Rel vs RelFS', sideNames{s}), ...
                pooledX, pooledY, opts.equivalence_margin);
        end
    end

    %% paired mean delta vs mean delta on first steps
    if runTests
        for c = 1:2
            pick = inFS & N.condition == c & isfinite(N.meanDelta) & isfinite(N.meanDeltaFS);
            summary = local_paired(summary, 'Mean Delt vs Mean DeltFS', ...
                N.meanDelta(pick), N.meanDeltaFS(pick), N.group(pick), conditionNames{c});
        end
    end

    %% counts quoted in the text
    counts = local_counts(N, opts.threshold, pairedX, pairedY, conditionNames);

    %% assemble output
    out = struct('summary', summary, 'equivalence', equivalence, 'counts', counts, ...
        'neurons', N);
end

%% LOCAL_NEURON_TABLE One row per globally significant event-locked neuron, with scalar summaries.
function N = local_neuron_table(T, minFirstSteps)
    n = height(T);
    condition = nan(n, 1);
    group = nan(n, 1);
    sig = false(n, 1);
    rel = nan(n, 1);
    relFS = nan(n, 1);
    nFS = nan(n, 1);
    meanFR = nan(n, 1);
    meanDelta = nan(n, 1);
    meanDeltaFS = nan(n, 1);

    %% read each row
    for r = 1:n
        condition(r) = local_condition_code(T.Behavior(r));
        group(r) = local_event_code(T.PSTH_onset_raw_best_behavior(r));
        sig(r) = local_scalar(T.PSTH_onset_sig_global(r)) == 1;
        rel(r) = local_scalar(T.reliabilityRatio_of_best(r));
        relFS(r) = local_scalar(T.reliabilityRatioFS_of_best(r));
        nFS(r) = local_scalar(T.NumFirstStep(r));
        meanFR(r) = mean(local_vector(T.FR_all(r)), 'omitnan');
        meanDelta(r) = local_mean_valid(local_vector(T.deltaWindow_of_best(r)));
        meanDeltaFS(r) = local_mean_valid(local_vector(T.deltaWindowFS_of_best(r)));
    end

    %% keep the neurons a comparison can place
    keep = sig & isfinite(condition) & isfinite(group);
    N = table(condition(keep), group(keep), rel(keep), relFS(keep), nFS(keep), ...
        meanFR(keep), meanDelta(keep), meanDeltaFS(keep), ...
        'VariableNames', {'condition', 'group', 'rel', 'relFS', 'nFS', ...
        'meanFR', 'meanDelta', 'meanDeltaFS'});
    N.fs_included = N.nFS >= minFirstSteps;
end

%% LOCAL_EMPTY_SUMMARY Zero-row summary table with the fixed column set.
function S = local_empty_summary()
    S = table(strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), zeros(0, 1), ...
        false(0, 1), zeros(0, 1), zeros(0, 1), 'VariableNames', ...
        {'Metric', 'Comparison', 'Test', 'StatName', 'p', 'Significant', 'Median_X', 'Median_Y'});
end

%% LOCAL_EMPTY_EQUIVALENCE Zero-row equivalence table.
function E = local_empty_equivalence()
    E = table(strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), ...
        zeros(0, 1), false(0, 1), zeros(0, 1), 'VariableNames', ...
        {'Comparison', 'n', 'MeanDiff', 'CI90_low', 'CI90_high', 'p_TOST', 'Equivalent', 'BF01'});
end

%% LOCAL_ADD Run one normality-gated unpaired test and append its row.
function S = local_add(S, metric, comparison, x, y, tail)
    x = x(:); x = x(~isnan(x));
    y = y(:); y = y(~isnan(y));

    %% a comparison needs both groups; otherwise record it as not testable
    if isempty(x) || isempty(y)
        S = [S; table(string(metric), string(comparison), "not testable", "", NaN, false, ...
            median(x), median(y), 'VariableNames', S.Properties.VariableNames)];
        return
    end

    %% choose the test
    isNormal = numel(x) >= 4 && ~lillietest(x) && numel(y) >= 4 && ~lillietest(y);
    if isNormal
        if strcmp(tail, 'right')
            [~, p] = ttest2(x, y, 'Tail', 'right');
        else
            [~, p] = ttest2(x, y);
        end
        testName = "Unpaired t-test"; statName = "t";
    else
        if strcmp(tail, 'right')
            p = ranksum(x, y, 'tail', 'right');
        else
            p = ranksum(x, y);
        end
        testName = "Wilcoxon rank-sum"; statName = "z";
    end

    %% append the row
    S = [S; table(string(metric), string(comparison), testName, statName, p, p < 0.05, ...
        median(x), median(y), 'VariableNames', S.Properties.VariableNames)];
end

%% LOCAL_STANDARD The five comparisons run for every per-neuron measure.
function S = local_standard(S, metric, N, values)
    cat = N.condition == 1;
    lad = N.condition == 2;
    right = ismember(N.group, [1 2]);
    left = ismember(N.group, [3 4]);

    rightCat = values(cat & right); leftCat = values(cat & left);
    rightLad = values(lad & right); leftLad = values(lad & left);
    S = local_add(S, metric, 'Catwalk: Right vs Left', rightCat, leftCat, 'right');
    S = local_add(S, metric, 'Ladder: Right vs Left', rightLad, leftLad, 'right');
    S = local_add(S, metric, 'Right leg: Catwalk vs Ladder', rightCat, rightLad, 'both');
    S = local_add(S, metric, 'Catwalk: Right swing vs Right stance', ...
        values(cat & N.group == 1), values(cat & N.group == 2), 'both');
    S = local_add(S, metric, 'Ladder: Right swing vs Right stance', ...
        values(lad & N.group == 1), values(lad & N.group == 2), 'both');
end

%% LOCAL_PAIRED Paired t-test or signed-rank on the differences, per limb.
function S = local_paired(S, metric, a, b, group, conditionLabel)
    sideNames = {'Right', 'Left'};
    sideGroups = {[1 2], [3 4]};
    for s = 1:2
        pick = ismember(group, sideGroups{s});
        x = a(pick); y = b(pick);
        if isempty(x)
            continue
        end
        %% gate on the differences, not on each side
        diffs = x - y;
        if numel(diffs) >= 4 && ~lillietest(diffs)
            [~, p] = ttest(x, y);
            testName = "Paired t-test"; statName = "t";
        else
            p = signrank(x, y);
            testName = "Wilcoxon signed-rank"; statName = "signedrank";
        end
        S = [S; table(string(metric), ...
            string(sprintf('%s %s: %s', conditionLabel, sideNames{s}, metric)), ...
            testName, statName, p, p < 0.05, median(x), median(y), ...
            'VariableNames', S.Properties.VariableNames)]; %#ok<AGROW>
    end
end

%% LOCAL_EQUIVALENCE Append the paired TOST and Bayes factor for one comparison.
function E = local_equivalence(E, label, x, y, margin)
    if numel(x) < 2
        return
    end
    [pTOST, ci, isEquiv, md] = local_paired_tost(x, y, margin, 0.05);
    BF01 = 1 / local_bayes_factor_paired(x, y);
    E = [E; table(string(label), numel(x), md, ci(1), ci(2), pTOST, isEquiv, BF01, ...
        'VariableNames', E.Properties.VariableNames)]; %#ok<AGROW>
end

%% LOCAL_PAIRED_TOST Two one-sided t-tests that x - y lies within +/- delta.
function [pTOST, ci, isEquivalent, meanDiff] = local_paired_tost(x, y, delta, alpha)
    d = x(:) - y(:);
    d = d(~isnan(d));
    n = numel(d);
    if n < 2
        pTOST = NaN; ci = [NaN NaN]; isEquivalent = false; meanDiff = NaN;
        return
    end

    %% two one-sided tests against -delta and +delta
    meanDiff = mean(d);
    se = std(d) / sqrt(n);
    df = n - 1;
    pLower = 1 - tcdf((meanDiff + delta) / se, df);
    pUpper = tcdf((meanDiff - delta) / se, df);
    pTOST = max(pLower, pUpper);
    isEquivalent = pTOST < alpha;

    %% 90 % interval that corresponds to alpha = 0.05
    tCrit = tinv(1 - alpha, df);
    ci = [meanDiff - tCrit * se, meanDiff + tCrit * se];
end

%% LOCAL_BAYES_FACTOR_PAIRED JZS Bayes factor (BF10) for a paired t-test on x - y.
function BF10 = local_bayes_factor_paired(x, y, r)
    arguments
        x
        y
        r (1,1) double = sqrt(2) / 2   % Cauchy prior scale on the effect size
    end
    d = x(:) - y(:);
    d = d(~isnan(d));
    n = numel(d);
    df = n - 1;

    % identical samples have no spread, so the evidence ratio is undefined
    if n < 2 || std(d) == 0
        BF10 = NaN;
        return
    end
    t = mean(d) / (std(d) / sqrt(n));

    % marginal likelihood under H1, integrated over the prior on g
    f = @(g) (1 + n .* g) .^ (-0.5) .* ...
        (1 + t .^ 2 ./ ((1 + n .* g) .* df)) .^ (-(df + 1) / 2) .* ...
        (r .^ 2 / 2) .^ 0.5 ./ gamma(0.5) .* g .^ (-1.5) .* exp(-r .^ 2 ./ (2 .* g));
    numerator = integral(f, 0, Inf);
    denominator = (1 + t .^ 2 / df) .^ (-(df + 1) / 2);
    BF10 = numerator / denominator;
end

%% LOCAL_COUNTS Numbers quoted in the text: share above threshold and share dropping on first steps.
function counts = local_counts(N, threshold, pairedX, pairedY, conditionNames)
    counts = struct();
    for c = 1:2
        % right-hindlimb neurons of this condition with a finite reliability
        values = N.rel(N.condition == c & ismember(N.group, [1 2]));
        values = values(~isnan(values));
        counts.(['above_threshold_' lower(conditionNames{c})]) = struct( ...
            'n_above', nnz(values > threshold), 'n_total', numel(values), ...
            'percent', 100 * nnz(values > threshold) / numel(values));
        drops = pairedY{c} < pairedX{c};
        counts.(['first_step_drop_' lower(conditionNames{c})]) = struct( ...
            'n_drop', nnz(drops), 'n_total', numel(drops), ...
            'percent', 100 * nnz(drops) / numel(drops));
    end
end

%% LOCAL_CONDITION_CODE 1 for catwalk/runway, 2 for ladder, NaN otherwise.
function code = local_condition_code(v)
    v = local_content(v);
    if isempty(v)
        code = NaN;
    elseif isnumeric(v) || islogical(v)
        code = double(v(1));
        if ~ismember(code, [1 2]); code = NaN; end
    else
        s = lower(strtrim(string(v)));
        if contains(s, 'catwalk') || contains(s, 'runway')
            code = 1;
        elseif contains(s, 'ladder')
            code = 2;
        else
            code = NaN;
        end
    end
end

%% LOCAL_EVENT_CODE 1..4 for right swing/stance and left swing/stance, NaN otherwise.
function code = local_event_code(v)
    v = local_content(v);
    code = NaN;
    if isempty(v)
        return
    end
    if isnumeric(v) || islogical(v)
        q = double(v(1));
        if q >= 1 && q <= 4; code = q; end
        return
    end
    s = lower(strtrim(string(v)));
    if contains(s, 'right') && contains(s, 'swing')
        code = 1;
    elseif contains(s, 'right') && contains(s, 'stance')
        code = 2;
    elseif contains(s, 'left') && contains(s, 'swing')
        code = 3;
    elseif contains(s, 'left') && contains(s, 'stance')
        code = 4;
    end
end

%% LOCAL_CONTENT Unwrap a table cell without changing what it holds.
function x = local_content(v)
    while iscell(v) && numel(v) == 1
        v = v{1};
    end
    x = v;
end

%% LOCAL_SCALAR First element of a table cell as a double, NaN if empty or not numeric.
function x = local_scalar(v)
    v = local_content(v);
    if isempty(v)
        x = NaN;
    elseif isnumeric(v) || islogical(v)
        x = double(v(1));
    elseif isstring(v) || ischar(v) || iscategorical(v)
        x = str2double(string(v(1)));
    else
        x = NaN;
    end
end

%% LOCAL_VECTOR A table cell as a double column, empty if not numeric.
function x = local_vector(v)
    v = local_content(v);
    if isempty(v)
        x = [];
    elseif isnumeric(v) || islogical(v)
        x = double(v(:));
    elseif isstring(v) || ischar(v) || iscategorical(v)
        x = str2double(string(v(:)));
    else
        x = [];
    end
end

%% LOCAL_MEAN_VALID Mean of the non-NaN values, NaN if there are none.
function m = local_mean_valid(v)
    v = v(~isnan(v));
    if isempty(v)
        m = NaN;
    else
        m = mean(v);
    end
end
