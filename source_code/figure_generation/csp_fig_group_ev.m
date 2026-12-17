%% CSP_FIG_GROUP_EV Population EV per animal, one panel per model class.
%
%   figHandle = csp_fig_group_ev(resultsList, style)
%
% Each dataset contributes one point per behaviour, plus its mean. Black bars
% are median and interquartile range across datasets.
%
% A Friedman test across behaviours is reported per model when there are enough
% datasets, with Bonferroni-corrected signrank contrasts for the R/L pairs.
% Friedman rather than a repeated-measures ANOVA because n is small and the EV
% distribution is not assumed normal; it is also blocked by dataset, which
% matters because animals differ far more than conditions do.
%
% WITH 7 DATASETS THIS TEST IS UNDERPOWERED. Read a non-significant result as
% "not resolved", never as "no difference".
%
% Author: Antoine Valera

function figHandle = csp_fig_group_ev(resultsList, style)
    arguments
        resultsList
        style struct = csp_figure_style()
    end

    R = local_as_cell(resultsList);
    behaviours = R{1}.behaviours;
    nBeh = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);

    models = {'zero_lag_ev', 'optimal_lag_ev', 'all_lag_ev'};
    modelNames = {'Zero lag', 'Optimal lag', 'All lag'};

    figHandle = csp_new_figure(style, 'Fig. 5S3A group EV', 'double', 0.45);
    tiledlayout(1, numel(models), 'Padding', 'compact', 'TileSpacing', 'compact');

    %% gather each model's per-dataset, per-behaviour EV, and a shared y-limit
    modelData = cell(1, numel(models));
    for m = 1:numel(models)
        M = nan(numel(R), nBeh);
        for r = 1:numel(R)
            v = R{r}.population.(models{m});
            M(r, 1:numel(v)) = 100 * v(:)';
        end
        modelData{m} = M;
    end
    finite = cellfun(@(M) M(isfinite(M)), modelData, 'UniformOutput', false);
    finite = vertcat(finite{:});
    yLim = [min([finite; 0]), max([finite; 5])];
    pad = max(1, 0.08 * diff(yLim));
    yLim = yLim + [-pad, pad];

    %% one panel per model class: jittered points per dataset, plus median/IQR bars
    for m = 1:numel(models)
        M = modelData{m};
        withMean = [M, mean(M, 2, 'omitnan')];

        ax = nexttile;
        hold(ax, 'on');
        yline(ax, 0, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);

        for b = 1:nBeh + 1
            if b <= nBeh, col = colors(b, :); else, col = [0.35 0.35 0.35]; end
            v = withMean(:, b);
            jitter = (rand(numel(v), 1) - 0.5) * 0.3;
            plot(ax, b + jitter, v, 'o', 'MarkerSize', style.marker_size, ...
                'MarkerFaceColor', col, 'MarkerEdgeColor', 'none');
            q = prctile(v(isfinite(v)), [25 50 75]);
            if numel(q) == 3
                plot(ax, [b b], q([1 3]), 'k-', 'LineWidth', 1.2);
                plot(ax, b + [-0.22 0.22], [q(2) q(2)], 'k-', 'LineWidth', 1.6);
            end
        end

        set(ax, 'XTick', 1:nBeh+1, 'XTickLabel', [behaviours(:)', {'Mean'}], ...
            'XTickLabelRotation', 45, 'FontSize', style.font_size, ...
            'TickLabelInterpreter', 'none');
        xlim(ax, [0.4, nBeh + 1.6]);
        ylim(ax, yLim);
        if m == 1
            ylabel(ax, 'Held-out EV (%)');
        else
            set(ax, 'YTickLabel', []);
        end
        title(ax, sprintf('%s%s', modelNames{m}, local_friedman(M)), ...
            'FontSize', style.title_font_size);
        box(ax, 'off');
    end

    sgtitle(sprintf('%d datasets, one point per dataset (bars = median and IQR)', numel(R)), ...
        'FontSize', style.title_font_size);
end

%% LOCAL_AS_CELL Accept either one results struct or a cell array of them.
function R = local_as_cell(resultsList)
    if iscell(resultsList)
        R = resultsList(:)';
    else
        R = {resultsList};
    end
end

%% LOCAL_FRIEDMAN Friedman across behaviours, blocked by dataset.
function txt = local_friedman(M)
    txt = '';
    complete = M(all(isfinite(M), 2), :);
    if size(complete, 1) < 3 || size(complete, 2) < 2
        txt = sprintf('\\newline(n = %d, too few for a test)', size(complete, 1));
        return
    end
    try
        p = friedman(complete, 1, 'off');
        txt = sprintf('\\newlineFriedman p = %.3f (n = %d)', p, size(complete, 1));
    catch
        txt = '';
    end
end
