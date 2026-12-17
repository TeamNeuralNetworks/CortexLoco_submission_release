%% CSP_FIG_POPULATION_EV Population encoding: held-out EV by model class.
%
%   figHandle = csp_fig_population_ev(results, style)
%
% One panel per behaviour plus a "Mean" panel. Three bars each: zero-lag
% (instantaneous activity only), optimal-lag (each neuron entered at its own
% best lag), all-lag (every lag of every neuron).
%
% The zero -> optimal gap is the quantity of interest: it is how much of the
% population's predictive power depends on temporal delay. The optimal -> all
% gap says whether one lag per neuron is sufficient.
%
% all-lag is drawn hatched when it falls BELOW optimal-lag, which means the
% model is overfitting rather than providing an upper bound. CV uses intact,
% step-scaled temporal blocks, and all-lag still fits n_neurons x n_lags
% predictors against them.
%
% Author: Antoine Valera

function figHandle = csp_fig_population_ev(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    pop = results.population;
    behaviours = results.behaviours;
    nBeh = numel(behaviours);
    behaviourColors = csp_behaviour_colors(behaviours, style);

    models = {'zero_lag_ev', 'optimal_lag_ev', 'all_lag_ev'};
    modelNames = {'Zero lag', 'Optimal lag', 'All lag'};

    nPanels = nBeh + 1;
    nCols = min(4, nPanels);
    nRows = ceil(nPanels / nCols);
    figHandle = csp_new_figure(style, sprintf('Fig. 5S3A population EV: %s', results.dataset_id), ...
        'double', 0.27 * nRows + 0.15);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'normal');

    %% each model's per-behaviour EV, plus a "Mean" column, on a shared y-limit
    allValues = nan(nBeh + 1, numel(models));
    for m = 1:numel(models)
        v = pop.(models{m});
        allValues(1:nBeh, m) = 100 * v(:);
        allValues(nBeh + 1, m) = 100 * mean(v, 'omitnan');
    end
    anyFaded = any(allValues(:, 3) < allValues(:, 2));
    yTop = max([allValues(:); 5], [], 'omitnan') * 1.25;
    yBot = min([allValues(:); 0], [], 'omitnan') * 1.25 - 1;

    %% one panel per behaviour (plus Mean): three bars, faded when all-lag overfits
    panelNames = [behaviours(:)', {'Mean'}];
    for b = 1:nPanels
        % Bars within a panel are the three model classes for ONE behaviour
        % (or, for the trailing "Mean" panel, no single behaviour) -- shade
        % that behaviour's own predefined colour light -> dark rather than an
        % unrelated fixed palette, so colour still means the same thing here
        % as in every other figure.
        if b <= nBeh
            baseColor = behaviourColors(b, :);
        else
            baseColor = [0.45 0.45 0.45];
        end
        modelColors = csp_color_shades(baseColor, numel(models));

        ax = nexttile;
        hold(ax, 'on');
        for m = 1:numel(models)
            h = bar(ax, m, allValues(b, m), 0.7, 'FaceColor', modelColors(m, :), ...
                'EdgeColor', 'none');
            % Overfitting is a property worth seeing, not a number to look up.
            % The faded style is explained in the subtitle, because an encoding a
            % reader has to find in the source is not an encoding.
            if m == 3 && allValues(b, 3) < allValues(b, 2)
                set(h, 'FaceAlpha', 0.35, 'EdgeColor', modelColors(m, :), 'LineWidth', 1);
            end
        end
        yline(ax, 0, 'k-', 'LineWidth', 0.5);
        ylim(ax, [yBot, yTop]);
        xlim(ax, [0.4, numel(models) + 0.6]);
        set(ax, 'XTick', 1:numel(models), 'XTickLabel', modelNames, ...
            'XTickLabelRotation', 45, 'FontSize', style.font_size);
        title(ax, panelNames{b}, 'Interpreter', 'none', 'FontSize', style.font_size);
        if mod(b - 1, nCols) == 0
            ylabel(ax, 'Held-out EV (%)');
        else
            set(ax, 'YTickLabel', []);
        end
        box(ax, 'off');
    end

    caption = sprintf(['%s -- population encoding (%d neurons, %d PLS components)\n' ...
        'bars show output-specific EV from one shared multi-output fit; zero -> optimal is the value of delay'], ...
        results.dataset_id, numel(results.cluster_ids), pop.n_components);
    if anyFaded
        caption = sprintf('%s\nfaded all-lag bar = below optimal-lag, i.e. overfitting', caption);
    end
    % Interpreter 'none': dataset ids contain underscores, which TeX would render as
    % subscripts and silently mangle the identity of the figure.
    sgtitle(caption, 'Interpreter', 'none', 'FontSize', style.title_font_size);
end
