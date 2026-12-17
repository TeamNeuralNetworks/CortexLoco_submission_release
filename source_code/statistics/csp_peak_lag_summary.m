%% CSP_PEAK_LAG_SUMMARY Best event and peak lag per neuron, anticipation counts, dispersion tests.
%
%   out = csp_peak_lag_summary(refTable)
%   out = csp_peak_lag_summary(refTable, 'optotagged_only', true)
%   out = csp_peak_lag_summary(refTable, 'best_event_rule', 'lag_quirk')
%
% Port of the numerical part of legacy_code/analysis/event_locking/Lolipop.m.
% Pure: reads an already-loaded reference table and returns tables, nothing is
% drawn or saved (csp_fig_peak_lag_* draw from the output).
%
% BEST EVENT. Of a neuron's four step events (1 R swing, 2 R stance, 3 L swing,
% 4 L stance), only the significant ones compete, and the winner is the one whose
% PSTH peak exceeds its own threshold by the most: argmax(|score| - |threshold|).
% This is the rule of the reliability analysis, of the reliability and delta-FR
% panels, of the density panels and of every statistic of the manuscript script.
% 'best_event_rule' = 'lag_quirk' reproduces the one place where the script
% subtracted the peak LAG instead of the threshold (its first lollipop figure, a
% leftover of an earlier score-difference rule): it changes the best event of a
% large share of neurons, so it is kept only to redraw that figure as it was.
%
% ANTICIPATION (right limb). A neuron is locked to the right limb when at least
% one of R swing / R stance is significant; its lag is that of the better of the
% two by the same rule. Anticipatory means lag < 0. 'interval_ms' counts the
% neurons whose lag falls inside the window (default -350 to -150 ms).
%
% DISPERSION. For each event, the lags of the neurons whose BEST event it is are
% compared between the two behaviours with Brown-Forsythe (Levene on medians),
% Fligner-Killeen, and IQR and MAD ratios (first behaviour over second) with
% percentile bootstrap CIs. Fewer than 4 neurons in a group skips the event.
%
% OPTIONS
%   'optotagged_only'  keep only table rows with optotagging == 1 (default false)
%   'best_event_rule'  'threshold' (default) | 'lag_quirk'
%   'interval_ms'      [-350 -150]
%   'n_boot'           bootstrap resamples (default 2000)
%   'seed'             bootstrap seed (default 12345)
%
% OUTPUT
%   .neurons      one row per neuron with PSTH results: condition, recording,
%                 cluster_id, best_event, best_lag_ms, best_event_right,
%                 best_lag_right_ms, reliability, delta_fr, lag_ms (n x 4),
%                 sig (n x 4), is_best (n x 4), optotagged
%   .anticipatory one row per behaviour: n_locked, n_anticipatory, pct_anticipatory,
%                 n_interval, pct_interval
%   .dispersion   one row per event: n_first, n_second, bf_F, bf_df1, bf_df2, bf_p,
%                 fk_chi2, fk_p, iqr_ratio, iqr_ci_lo, iqr_ci_hi, mad_ratio,
%                 mad_ci_lo, mad_ci_hi (NaN when skipped)
%   .behaviours   {'runway','ladder'}; .event_names; .options
%
% Author: Charlotte Bichara

function out = csp_peak_lag_summary(refTable, varargin)
    arguments
        refTable table
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('optotagged_only', false, ...
        'best_event_rule', 'threshold', 'interval_ms', [-350 -150], ...
        'n_boot', 2000, 'seed', 12345), 'csp_peak_lag_summary', varargin);
    opts.best_event_rule = validatestring(opts.best_event_rule, {'threshold', 'lag_quirk'});

    %% validate the columns and apply the optional optotagging filter
    required = {'Behavior', 'Recording', 'Cluster_ID', 'PSTH_onset_lag_ms_by_behavior', ...
        'PSTH_onset_sig_by_behavior', 'PSTH_onset_score_by_behavior', ...
        'PSTH_onset_threshold_by_behavior'};
    missing = required(~ismember(required, refTable.Properties.VariableNames));
    if ~isempty(missing)
        error('csp_peak_lag_summary:missingColumns', ...
            'Reference table is missing %s.', strjoin(missing, ', '));
    end
    if opts.optotagged_only
        if ~ismember('optotagging', refTable.Properties.VariableNames)
            error('csp_peak_lag_summary:noOptotagging', ...
                'optotagged_only needs the optotagging column.');
        end
        refTable = refTable(refTable.optotagging == 1, :);
    end

    behaviours = {'runway', 'ladder'};
    eventNames = {'R swing', 'R stance', 'L swing', 'L stance'};

    %% one row per neuron with a PSTH, in the script's table order
    neurons = table();
    for b = 1:numel(behaviours)
        rows = refTable(strcmp(refTable.Behavior, csp_legacy_condition_label(behaviours{b})), :);
        rows = sortrows(rows, {'Recording', 'Cluster_ID'});
        neurons = [neurons; local_neuron_rows(rows, behaviours{b}, opts)]; %#ok<AGROW>
    end

    %% right-limb anticipation per behaviour
    anticipatory = local_anticipatory(neurons, behaviours, opts);

    %% dispersion of the best-event lags between the two behaviours
    stream = RandStream('twister', 'Seed', opts.seed);
    dispersion = local_dispersion(neurons, behaviours, eventNames, opts, stream);

    out = struct('neurons', neurons, 'anticipatory', anticipatory, ...
        'dispersion', dispersion, 'behaviours', {behaviours}, ...
        'event_names', {eventNames}, 'options', opts);
end

%% LOCAL_NEURON_ROWS Best event and its lag, reliability and delta FR for every neuron of one behaviour.
function T = local_neuron_rows(rows, condition, opts)
    n = height(rows);
    hasRel = ismember('reliabilityRatio_of_best', rows.Properties.VariableNames);
    hasDelta = ismember('deltaWindow_of_best', rows.Properties.VariableNames);
    hasOpto = ismember('optotagging', rows.Properties.VariableNames);

    keep = false(n, 1);
    lag = nan(n, 4); sig = false(n, 4); isBest = false(n, 4);
    bestEvent = nan(n, 1); bestLag = nan(n, 1);
    bestRight = nan(n, 1); bestLagRight = nan(n, 1);
    reliability = nan(n, 1); delta = nan(n, 1); opto = false(n, 1);

    for i = 1:n
        lags = rows.PSTH_onset_lag_ms_by_behavior{i};
        s = rows.PSTH_onset_sig_by_behavior{i};
        if isempty(lags) || isempty(s)
            continue
        end
        keep(i) = true;
        lag(i, :) = lags(:)';
        sig(i, :) = logical(s(:)');
        score = abs(rows.PSTH_onset_score_by_behavior{i}(:)');
        if strcmp(opts.best_event_rule, 'threshold')
            margin = score - abs(rows.PSTH_onset_threshold_by_behavior{i}(:)');
        else
            margin = score - abs(lag(i, :));
        end

        % best of all four events
        [bestEvent(i), bestLag(i)] = local_best(margin, sig(i, :), lag(i, :), 1:4);
        if ~isnan(bestEvent(i))
            isBest(i, bestEvent(i)) = true;
        end

        % best of the right-limb events, by the threshold rule as in the script
        rightMargin = score - abs(rows.PSTH_onset_threshold_by_behavior{i}(:)');
        [bestRight(i), bestLagRight(i)] = local_best(rightMargin, sig(i, :), lag(i, :), 1:2);

        if hasRel
            reliability(i) = local_first(rows.reliabilityRatio_of_best, i);
        end
        if hasDelta
            delta(i) = mean(local_values(rows.deltaWindow_of_best, i), 'omitnan');
        end
        if hasOpto
            opto(i) = rows.optotagging(i) == 1;
        end
    end

    T = table(repmat(string(condition), nnz(keep), 1), rows.Recording(keep), ...
        rows.Cluster_ID(keep), bestEvent(keep), bestLag(keep), bestRight(keep), ...
        bestLagRight(keep), reliability(keep), delta(keep), lag(keep, :), ...
        sig(keep, :), isBest(keep, :), opto(keep), ...
        'VariableNames', {'condition', 'recording', 'cluster_id', 'best_event', ...
        'best_lag_ms', 'best_event_right', 'best_lag_right_ms', 'reliability', ...
        'delta_fr', 'lag_ms', 'sig', 'is_best', 'optotagged'});
end

%% LOCAL_BEST Winner among the significant events of one neuron, or NaN when none qualifies.
function [event, lagMs] = local_best(margin, sig, lag, among)
    margin = margin(among);
    s = sig(among);
    event = NaN;
    lagMs = NaN;
    if ~any(s)
        return
    end
    margin(~s) = -Inf;
    [~, k] = max(margin);
    event = among(k);
    lagMs = lag(event);
end

%% LOCAL_FIRST First value of a table cell or numeric entry.
function v = local_first(col, i)
    x = local_values(col, i);
    if isempty(x); v = NaN; else; v = x(1); end
end

%% LOCAL_VALUES Row i of a column that may be numeric or a cell of vectors.
function x = local_values(col, i)
    if iscell(col)
        x = col{i};
    else
        x = col(i);
    end
end

%% LOCAL_ANTICIPATORY Right-limb locked neurons whose best right event peaks before the event.
function T = local_anticipatory(neurons, behaviours, opts)
    nb = numel(behaviours);
    nLocked = zeros(nb, 1); nAnt = zeros(nb, 1); nInterval = zeros(nb, 1);
    for b = 1:nb
        lagRight = neurons.best_lag_right_ms(strcmp(neurons.condition, behaviours{b}) & ...
            ~isnan(neurons.best_event_right));
        nLocked(b) = numel(lagRight);
        nAnt(b) = nnz(lagRight < 0);
        nInterval(b) = nnz(lagRight >= opts.interval_ms(1) & lagRight <= opts.interval_ms(2));
    end
    T = table(string(behaviours(:)), nLocked, nAnt, 100 * nAnt ./ nLocked, ...
        nInterval, 100 * nInterval ./ nLocked, 'VariableNames', {'condition', ...
        'n_locked', 'n_anticipatory', 'pct_anticipatory', 'n_interval', 'pct_interval'});
end

%% LOCAL_DISPERSION Between-behaviour spread tests on the best-event lags, per event.
function T = local_dispersion(neurons, behaviours, eventNames, opts, stream)
    nEvents = numel(eventNames);
    cols = {'n_first', 'n_second', 'bf_F', 'bf_df1', 'bf_df2', 'bf_p', 'fk_chi2', ...
        'fk_p', 'iqr_ratio', 'iqr_ci_lo', 'iqr_ci_hi', 'mad_ratio', 'mad_ci_lo', 'mad_ci_hi'};
    M = nan(nEvents, numel(cols));
    for k = 1:nEvents
        g = cell(1, 2);
        for b = 1:2
            in = strcmp(neurons.condition, behaviours{b}) & neurons.is_best(:, k);
            lags = neurons.lag_ms(in, k);
            g{b} = lags(~isnan(lags));
        end
        M(k, 1:2) = [numel(g{1}), numel(g{2})];
        if numel(g{1}) < 4 || numel(g{2}) < 4
            continue
        end

        %% Brown-Forsythe: Levene on medians
        [pBf, statsBf] = vartestn([g{1}(:); g{2}(:)], ...
            [ones(numel(g{1}), 1); 2 * ones(numel(g{2}), 1)], ...
            'TestType', 'BrownForsythe', 'Display', 'off');
        M(k, 3:6) = [statsBf.fstat, statsBf.df(1), statsBf.df(2), pBf];

        %% Fligner-Killeen
        [pFk, chi2] = local_fligner_killeen({g{1}, g{2}});
        M(k, 7:8) = [chi2, pFk];

        %% IQR and MAD ratios with bootstrap CIs
        madFun = @(x) mad(x, 1);
        ciIqr = local_boot_ratio_ci(g{1}, g{2}, @iqr, opts.n_boot, stream);
        ciMad = local_boot_ratio_ci(g{1}, g{2}, madFun, opts.n_boot, stream);
        M(k, 9:14) = [iqr(g{1}) / iqr(g{2}), ciIqr, madFun(g{1}) / madFun(g{2}), ciMad];
    end
    T = [table(string(eventNames(:)), 'VariableNames', {'event'}), ...
        array2table(M, 'VariableNames', cols)];
end

%% LOCAL_BOOT_RATIO_CI Percentile bootstrap CI of a statistic ratio between two independent groups.
function ci = local_boot_ratio_ci(g1, g2, statFun, nBoot, stream)
    g1 = g1(:); g2 = g2(:);
    ratios = nan(nBoot, 1);
    for b = 1:nBoot
        s1 = g1(randi(stream, numel(g1), numel(g1), 1));
        s2 = g2(randi(stream, numel(g2), numel(g2), 1));
        d2 = statFun(s2);
        if d2 == 0
            continue
        end
        ratios(b) = statFun(s1) / d2;
    end
    ratios = ratios(~isnan(ratios));
    ci = prctile(ratios, [2.5 97.5]);
    ci = ci(:)';
end

%% LOCAL_FLIGNER_KILLEEN Rank-based test of equal dispersion (median-centred normal scores).
function [pValue, stat] = local_fligner_killeen(groups)
    k = numel(groups);
    allData = []; allGroup = [];
    for i = 1:k
        allData = [allData; groups{i}(:)]; %#ok<AGROW>
        allGroup = [allGroup; i * ones(numel(groups{i}), 1)]; %#ok<AGROW>
    end
    nTotal = numel(allData);

    % absolute deviation from each group's own median, ranked with ties averaged
    centred = allData;
    for i = 1:k
        in = allGroup == i;
        centred(in) = abs(allData(in) - median(allData(in)));
    end
    scores = norminv(0.5 + tiedrank(centred) ./ (2 * (nTotal + 1)));

    % between-group sum of squares of the scores over their variance
    stat = 0;
    for i = 1:k
        in = allGroup == i;
        stat = stat + sum(in) * (mean(scores(in)) - mean(scores))^2;
    end
    stat = stat / var(scores, 1);
    pValue = 1 - chi2cdf(stat, k - 1);
end
