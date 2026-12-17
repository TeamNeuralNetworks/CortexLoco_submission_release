%% CSP_KINEMATIC_STEP_AMPLITUDE_SUMMARY Population summary of real-vs-predicted step-amplitude tracking, per condition.
%
%   S = csp_kinematic_step_amplitude_summary(groupStats)
%   S = csp_kinematic_step_amplitude_summary(groupStats, 'alpha', 0.01)
%
% GROUPSTATS is csp_kinematic_step_examples' per-pair table with a
% 'condition' column added: one row per dataset x neuron x behaviour, with
% dataset_id, cluster_id, behaviour, ev, n_steps, r, p_value, pred_rel_var
% and condition. This reduces it to one row per scope -- 'pooled', then each
% condition present -- answering the population question the per-pair
% correlations cannot answer one at a time: across every significant pair,
% does predicted step amplitude track the real one more often than chance,
% or has the model only learned the average step?
%
% The pair population is the one the step-amplitude stats figure draws
% (finite r and p_value), and a neuron counts as tracking under the same rule
% that figure uses (any of its pairs with p < alpha and r > 0), so the numbers
% here agree with the figures drawn from the same groupStats.
%
% COLUMNS
%   scope                     'pooled' or a condition name
%   n_pairs, n_neurons        finite pairs, and the distinct neurons among them
%   median_r, q25_r, q75_r    distribution of the per-pair correlations
%   n_positive, frac_positive pairs with r > 0
%   sign_test_p               exact two-sided binomial test of n_positive
%                             against half the non-zero pairs; needs no
%                             toolbox, so it is always filled
%   signrank_p                one-sample Wilcoxon signed-rank test of r
%                             against 0, as the figure reports it; NaN when
%                             the Statistics Toolbox is unavailable
%   n_sig_positive            pairs with p < alpha and r > 0
%   n_sig_negative            pairs with p < alpha and r < 0. Under a
%                             rhythm-only population the two are about equal,
%                             which makes this pair the quickest read of one
%   n_neurons_any_tracking, frac_neurons_any_tracking
%                             neurons with at least one tracking pair
%   n_neurons_best_tracking, frac_neurons_best_tracking
%                             neurons whose highest-EV pair tracks. The
%                             stricter reading: "any" gets more chances the
%                             more joints a neuron is significant on
%   median_pred_rel_var       median std(predicted)/std(real) step amplitude,
%                             i.e. how far the predictions actually move
%
% Author: Antoine Valera

function S = csp_kinematic_step_amplitude_summary(groupStats, varargin)
    arguments
        groupStats table
    end
    arguments (Repeating)
        varargin
    end

    opts = csp_parse_options(struct('alpha', 0.05), ...
        'csp_kinematic_step_amplitude_summary', varargin);

    %% validate inputs
    required = {'dataset_id', 'cluster_id', 'ev', 'r', 'p_value', 'pred_rel_var', 'condition'};
    missing = setdiff(required, groupStats.Properties.VariableNames);
    if ~isempty(missing)
        error('csp_kinematic_step_amplitude_summary:missingColumns', ...
            'groupStats is missing column(s): %s.', strjoin(missing, ', '));
    end

    %% keep only the pairs the stats figure draws
    valid = isfinite(groupStats.r) & isfinite(groupStats.p_value);
    G = groupStats(valid, :);
    % Text columns may arrive as string or categorical from a readtable
    % round-trip; the counting below compares cellstr.
    G.dataset_id = cellstr(G.dataset_id);
    G.condition = cellstr(G.condition);

    %% one scope for the pooled population, then one per condition present
    conditions = unique(G.condition, 'stable');
    scopes = [{'pooled'}; conditions(:)];
    rows = cell(numel(scopes), 1);
    for s = 1:numel(scopes)
        if strcmp(scopes{s}, 'pooled')
            mask = true(height(G), 1);
        else
            mask = strcmp(G.condition, scopes{s});
        end
        rows{s} = local_scope_row(scopes{s}, G(mask, :), opts.alpha);
    end
    S = vertcat(rows{:});
end

%% LOCAL_SCOPE_ROW One summary row for the pairs of a single scope.
function row = local_scope_row(scope, G, alpha)
    %% pair-level counts
    r = G.r;
    nPairs = numel(r);
    nPositive = nnz(r > 0);
    sigPositive = G.p_value < alpha & r > 0;
    sigNegative = G.p_value < alpha & r < 0;

    %% neuron-level counts
    % A neuron is (dataset, cluster): cluster ids repeat across datasets, so
    % the dataset has to be part of the key or two animals' neurons would merge.
    nNeurons = 0;
    nAnyTracking = 0;
    nBestTracking = 0;
    if nPairs > 0
        neuronKey = strcat(G.dataset_id, {'#'}, ...
            arrayfun(@(c) sprintf('%d', c), G.cluster_id, 'UniformOutput', false));
        [keys, ~, owner] = unique(neuronKey);
        nNeurons = numel(keys);
        for n = 1:nNeurons
            members = find(owner == n);
            % "any": the figure's rule, one tracking pair is enough
            nAnyTracking = nAnyTracking + any(sigPositive(members));
            % "best": only the pair the model fit best is asked; first max on ties
            [~, best] = max(G.ev(members));
            nBestTracking = nBestTracking + sigPositive(members(best));
        end
    end

    %% tests of r against zero
    % Pairs with r exactly zero carry no sign, so the sign test drops them.
    signP = local_sign_test(nPositive, nnz(r ~= 0));
    rankP = local_signrank(r);

    %% assemble the row
    row = table({scope}, nPairs, nNeurons, ...
        local_median(r), local_quantile(r, 0.25), local_quantile(r, 0.75), ...
        nPositive, nPositive / nPairs, signP, rankP, ...
        nnz(sigPositive), nnz(sigNegative), ...
        nAnyTracking, nAnyTracking / nNeurons, nBestTracking, nBestTracking / nNeurons, ...
        local_median(G.pred_rel_var), ...
        'VariableNames', {'scope', 'n_pairs', 'n_neurons', ...
            'median_r', 'q25_r', 'q75_r', ...
            'n_positive', 'frac_positive', 'sign_test_p', 'signrank_p', ...
            'n_sig_positive', 'n_sig_negative', ...
            'n_neurons_any_tracking', 'frac_neurons_any_tracking', ...
            'n_neurons_best_tracking', 'frac_neurons_best_tracking', ...
            'median_pred_rel_var'});
end

%% LOCAL_SIGN_TEST Exact two-sided binomial test of nPositive successes in n fair trials.
function p = local_sign_test(nPositive, n)
    if n == 0
        p = NaN;
        return
    end
    % Sum the smaller tail in log space so large n does not overflow nchoosek,
    % then double it for the two-sided test and cap at 1.
    k = min(nPositive, n - nPositive);
    i = 0:k;
    logTerms = gammaln(n + 1) - gammaln(i + 1) - gammaln(n - i + 1) - n * log(2);
    p = min(1, 2 * sum(exp(logTerms)));
end

%% LOCAL_SIGNRANK One-sample Wilcoxon signed-rank test of r against 0, or NaN without the toolbox.
function p = local_signrank(r)
    p = NaN;
    if numel(r) < 2 || exist('signrank', 'file') ~= 2
        return
    end
    try
        p = signrank(r);
    catch
        % A toolbox present but unlicensed errors at call time; the sign test
        % above still gives the population answer, so this stays NaN.
        p = NaN;
    end
end

%% LOCAL_MEDIAN Median over finite values, NaN when there are none.
function m = local_median(x)
    x = x(isfinite(x));
    if isempty(x)
        m = NaN;
    else
        m = median(x);
    end
end

%% LOCAL_QUANTILE Linear-interpolation quantile over finite values, without the Statistics Toolbox.
function q = local_quantile(x, prob)
    x = sort(x(isfinite(x)));
    if isempty(x)
        q = NaN;
        return
    end
    % Position 1 + prob*(n-1) between order statistics, interpolated linearly.
    pos = 1 + prob * (numel(x) - 1);
    lo = floor(pos);
    hi = ceil(pos);
    q = x(lo) + (pos - lo) * (x(hi) - x(lo));
end
