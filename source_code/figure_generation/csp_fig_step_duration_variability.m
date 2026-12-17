%% CSP_FIG_STEP_DURATION_VARIABILITY Step-duration variability, runway and ladder side by side.
%
%   figHandle = csp_fig_step_duration_variability(variability, style, 'view', 'kde')
%
% VARIABILITY is a 1x2 cell {runway, ladder} of csp_step_duration_variability()
% outputs. 'view' is 'kde' (pooled density of the median-centred step durations)
% or 'scatter' (one row per recording, centred step durations). Both views share
% the x range of the density of their task.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_step_duration_variability(variability, style, opts)
    arguments
        variability cell
        style struct = csp_figure_style()
        opts.view char {mustBeMember(opts.view, {'kde', 'scatter'})} = 'kde'
        opts.names cell = {'Runway', 'Ladder'}
    end

    figHandle = csp_new_figure(style, 'Step duration variability', 'double', 0.42);
    tl = tiledlayout(figHandle, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    for p = 1:2
        v = variability{p};
        ax = nexttile(tl);
        hold(ax, 'on');
        xl = [v.kde_x(1), v.kde_x(end)];

        if strcmp(opts.view, 'kde')
            %% pooled density
            fill(ax, [v.kde_x, fliplr(v.kde_x)], [v.kde_y, zeros(1, numel(v.kde_x))], ...
                [0 0 0], 'FaceAlpha', 0.08, 'EdgeColor', 'none');
            plot(ax, v.kde_x, v.kde_y, 'k-', 'LineWidth', 1.5);
            xline(ax, 0, '--', 'Color', [0.5 0.5 0.5]);
            ylabel(ax, 'Density');
            set(ax, 'YTick', []);
        else
            %% one row per recording, deterministic vertical jitter
            nRec = numel(v.per_recording);
            blue = [linspace(0.75, 0.08, nRec)', linspace(0.85, 0.38, nRec)', ...
                linspace(0.95, 0.65, nRec)'];
            for k = 1:nRec
                d = v.per_recording{k};
                jitter = 0.35 * (mod(0.618034 * (1:numel(d))', 1) - 0.5);
                scatter(ax, d, k + jitter, 8, blue(k, :), 'filled', ...
                    'MarkerFaceAlpha', 0.35, 'MarkerEdgeAlpha', 0);
            end
            xline(ax, 0, '--', 'Color', [0.5 0.5 0.5]);
            ylim(ax, [0.3, nRec + 0.7]);
            set(ax, 'YDir', 'reverse');
            ylabel(ax, 'Recording');
        end
        xlim(ax, xl);
        xlabel(ax, '\Delta step duration (s)');
        title(ax, opts.names{p});
        box(ax, 'off');
    end
end
