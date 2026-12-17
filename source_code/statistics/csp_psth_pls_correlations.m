%% CSP_PSTH_PLS_CORRELATIONS Pearson agreement between PSTH and PLS2-onset, per condition.
%
%   T = csp_psth_pls_correlations(comparisons)
%
% COMPARISONS is a cell array of csp_run_psth_pls_compare() results structs
% (one per dataset, both conditions). Pairs (neuron x channel) are pooled per
% condition, exactly as csp_fig_psth_pls_group pools them, and four
% correlations are computed (all are quoted in the text):
%
%   effect_all_pairs         PSTH peak |null z| against PLS held-out EV (%), all finite pairs
%   effect_both_significant  the same, pairs significant under both methods
%   lag_all_pairs            PSTH lag against PLS lag (ms), all finite pairs
%   lag_both_significant     the same, pairs significant under both methods
%
% (Fig. 5d draws the two effect measures only.)
%
% OUTPUT: table with one row per (measure, condition): r, p (Pearson), n.
%
% Author: Matilde Cordero-Erausquin

function T = csp_psth_pls_correlations(comparisons)
    arguments
        comparisons cell
    end

    conditions = {'runway', 'ladder'};
    measure = strings(0, 1); condition = strings(0, 1);
    r = zeros(0, 1); p = zeros(0, 1); n = zeros(0, 1);

    for c = 1:numel(conditions)
        %% pool the pairs of this condition across datasets
        use = cellfun(@(x) strcmpi(x.condition, conditions{c}), comparisons);
        if ~any(use)
            error('csp_psth_pls_correlations:missingCondition', ...
                'No comparison artifact for %s.', conditions{c});
        end
        R = comparisons(use);
        z = cell2mat(cellfun(@(x) x.psth_peak_z, R(:), 'UniformOutput', false));
        ev = cell2mat(cellfun(@(x) 100 * x.pls_ev, R(:), 'UniformOutput', false));
        psthLag = cell2mat(cellfun(@(x) x.psth_lag_ms, R(:), 'UniformOutput', false));
        plsLag = cell2mat(cellfun(@(x) x.pls_lag_ms, R(:), 'UniformOutput', false));
        psthSig = logical(cell2mat(cellfun(@(x) x.psth_sig, R(:), 'UniformOutput', false)));
        plsSig = logical(cell2mat(cellfun(@(x) x.pls_sig, R(:), 'UniformOutput', false)));

        %% effect size over all finite pairs
        [rr, pp, nn] = local_pearson(z, ev, isfinite(z) & isfinite(ev));
        measure(end + 1, 1) = "effect_all_pairs"; condition(end + 1, 1) = conditions{c}; %#ok<AGROW>
        r(end + 1, 1) = rr; p(end + 1, 1) = pp; n(end + 1, 1) = nn; %#ok<AGROW>

        %% effect size over pairs significant under both methods
        [rr, pp, nn] = local_pearson(z, ev, isfinite(z) & isfinite(ev) & psthSig & plsSig);
        measure(end + 1, 1) = "effect_both_significant"; condition(end + 1, 1) = conditions{c}; %#ok<AGROW>
        r(end + 1, 1) = rr; p(end + 1, 1) = pp; n(end + 1, 1) = nn; %#ok<AGROW>

        %% lag over all finite pairs
        [rr, pp, nn] = local_pearson(psthLag, plsLag, isfinite(psthLag) & isfinite(plsLag));
        measure(end + 1, 1) = "lag_all_pairs"; condition(end + 1, 1) = conditions{c}; %#ok<AGROW>
        r(end + 1, 1) = rr; p(end + 1, 1) = pp; n(end + 1, 1) = nn; %#ok<AGROW>

        %% lag over pairs significant under both methods
        [rr, pp, nn] = local_pearson(psthLag, plsLag, ...
            isfinite(psthLag) & isfinite(plsLag) & psthSig & plsSig);
        measure(end + 1, 1) = "lag_both_significant"; condition(end + 1, 1) = conditions{c}; %#ok<AGROW>
        r(end + 1, 1) = rr; p(end + 1, 1) = pp; n(end + 1, 1) = nn; %#ok<AGROW>
    end

    T = table(measure, condition, r, p, n);
end

%% LOCAL_PEARSON Pearson r and p over the masked pairs; NaN when fewer than three.
function [r, p, n] = local_pearson(x, y, mask)
    x = x(mask);
    y = y(mask);
    n = numel(x);
    r = NaN;
    p = NaN;
    if n >= 3
        [r, p] = corr(x, y, 'Type', 'Pearson');
    end
end
