%% CSP_FIG_GROUP_CHANNEL_PAIRS Significant neuron x behaviour PAIRS per channel, not one label per neuron.
%
%   figHandle = csp_fig_group_channel_pairs(resultsList, style)
%   figHandle = csp_fig_group_channel_pairs(resultsList, style, 'correction', 'raw')
%
% Companion to csp_fig_group_pie.m's pie 3 ("preferred channel among
% significant neurons"), which is a pie, and a pie can only give each neuron
% one slice -- so a neuron significant on three channels is silently counted
% under just its highest-EV one. This figure counts every PAIR instead: a bar
% per channel, height = how many neuron x behaviour pairs clear the null on
% that channel, so a multi-channel neuron contributes to every bar it clears.
% The two figures answer different questions on purpose (see
% csp_fig_group_pie.m's own header on why a large multi-channel slice there is
% a diagnostic about gait-rhythm correlation, not mixed selectivity) -- this
% one is the place to read "how much does channel X get clearance from,
% total," not "what does each neuron mostly do."
%
% OPTIONS
%   'correction'   which PLS null p-value counts as significant: 'fwer'
%                  (max-statistic corrected), 'raw', or 'auto' (default --
%                  matches whichever correction THIS run's own null was
%                  computed with, results.null.correction, so this figure's
%                  counts agree with csp_fig_population_map/csp_fig_group_pie/
%                  csp_fig_kinematic_group_map on the same run rather than
%                  silently defaulting to a different threshold than they use.
%                  A legacy_cleanup_v2 run computes its null with
%                  multiple_comparison='none', for instance, so those sibling
%                  figures all read raw p-values for it -- hardcoding 'fwer'
%                  here would count a different, incompatible set of
%                  neurons x behaviour pairs as significant on that same run.)
%
% Author: Antoine Valera

function figHandle = csp_fig_group_channel_pairs(resultsList, style, varargin)
    arguments
        resultsList
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('correction', 'auto'), ...
        'csp_fig_group_channel_pairs', varargin);
    opts.correction = validatestring(opts.correction, {'fwer', 'raw', 'auto'});

    R = local_as_cell(resultsList);
    behaviours = R{1}.behaviours;
    nBeh = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);

    if ~R{1}.null.computed
        figHandle = local_no_null_figure(R, style);
        return
    end
    opts.correction = local_resolve_correction(opts.correction, R);

    %% count every significant (neuron, behaviour) pair per channel, and how many neurons contribute at all
    pairCounts = zeros(1, nBeh);
    nTotalNeurons = 0;
    nAnyChannel = 0;
    for r = 1:numel(R)
        res = R{r};
        if strcmp(opts.correction, 'raw')
            pValue = res.null.p_value_raw;
        else
            pValue = res.null.p_value_fwer;
        end
        sig = pValue < res.null.alpha;
        pairCounts = pairCounts + sum(sig, 1);
        nTotalNeurons = nTotalNeurons + numel(res.cluster_ids);
        nAnyChannel = nAnyChannel + nnz(any(sig, 2));
    end

    figHandle = csp_new_figure(style, 'FigPie group, all-significant pairs', 'single', 0.7);
    ax = axes(figHandle);
    hold(ax, 'on');
    b = bar(ax, categorical(behaviours, behaviours), pairCounts, 0.6, 'FaceColor', 'flat');
    b.CData = colors;
    for k = 1:nBeh
        text(ax, k, pairCounts(k) + 0.02 * max([pairCounts, 1]), sprintf('%d', pairCounts(k)), ...
            'HorizontalAlignment', 'center', 'FontSize', style.font_size);
    end
    ylabel(ax, 'Significant neuron x behaviour pairs (n)');
    box(ax, 'off');
    title(ax, sprintf(['%d datasets pooled -- %d pairs from %d/%d neurons significant on >=1 channel ' ...
        '(a neuron can count in more than one bar)'], numel(R), sum(pairCounts), nAnyChannel, nTotalNeurons), ...
        'FontSize', style.title_font_size, 'Interpreter', 'none');
end

%% LOCAL_RESOLVE_CORRECTION 'auto' matches whatever correction this run's own null used.
function correction = local_resolve_correction(requested, R)
    if ~strcmp(requested, 'auto')
        correction = requested;
        return
    end
    runCorrection = R{1}.null.correction;
    mismatched = ~cellfun(@(r) strcmp(r.null.correction, runCorrection), R);
    if any(mismatched)
        error('csp_fig_group_channel_pairs:mixedCorrection', ...
            ['The supplied results were not all computed with the same null correction. ' ...
             'Re-run consistently, or pass ''correction'' explicitly to override.']);
    end
    if strcmp(runCorrection, 'none')
        correction = 'raw';
    else
        correction = 'fwer';
    end
end

%% LOCAL_AS_CELL Accept either one results struct or a cell array of them.
function R = local_as_cell(resultsList)
    if iscell(resultsList)
        R = resultsList(:)';
    else
        R = {resultsList};
    end
end

%% LOCAL_NO_NULL_FIGURE A placeholder panel explaining why nothing can be shown.
function figHandle = local_no_null_figure(R, style)
    figHandle = csp_new_figure(style, 'FigPie group, all-significant pairs', 'single', 0.5);
    ax = axes(figHandle);
    axis(ax, 'off');
    text(ax, 0.5, 0.5, sprintf(['No permutation null was computed.\n' ...
        'This figure counts significant pairs, so it needs one.\n\n' ...
        'Re-run with csp_params_pls(''n_shuffle'', 200).']), ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size + 2);
    title(ax, sprintf('%d datasets -- nothing to show', numel(R)), ...
        'FontSize', style.title_font_size);
end
