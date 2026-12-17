%% CSP_FIG_PSTH_HEATMAP Event-locked firing rate, one heatmap per event.
%
%   figHandle = csp_fig_psth_heatmap(results, style)
%
% Rows are neurons, columns are time relative to event onset, colour is the
% null-standardized rate when inference is available, otherwise the explicitly
% labelled descriptive pre-event z-score. A diverging scale centred on zero, so
% suppression and excitation are equally visible.
%
% Neurons are sorted ONCE, by the time of their peak response to the first
% event, and that order is reused in every panel. Sorting each panel
% independently would produce a diagonal in all four regardless of the data --
% the classic way to manufacture sequence structure that is not there.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_psth_heatmap(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    events = results.events;
    nEvents = numel(events);
    nNeurons = numel(results.cluster_ids);
    t = results.time_ms;
    [z, zLabel] = csp_psth_figure_data(results);

    %% sort by peak latency to the FIRST event, then keep that order everywhere
    [~, peakBin] = max(z(:, 1, :), [], 3, 'omitnan');
    [~, order] = sort(peakBin(:));

    finite = z(isfinite(z));
    if isempty(finite)
        error('csp_fig_psth_heatmap:noData', 'The selected PSTH z-score contains no finite values.');
    end
    lim = prctile(abs(finite), 99);
    if ~isfinite(lim) || lim <= 0; lim = 1; end

    figHandle = csp_new_figure(style, sprintf('Fig. 3G PSTH heatmap: %s', results.dataset_id), 'double', 0.55);
    tiledlayout(1, nEvents, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% one heatmap panel per event, sharing the neuron order and colour scale
    for e = 1:nEvents
        ax = nexttile;
        hold(ax, 'on');
        M = squeeze(z(order, e, :));
        imagesc(ax, t, 1:nNeurons, M);
        set(ax, 'CLim', [-lim, lim], 'YDir', 'reverse');
        colormap(ax, local_diverging());

        xline(ax, 0, 'Color', [0 0 0 0.6], 'LineWidth', 0.8);

        xlim(ax, [t(1), t(end)]);
        ylim(ax, [0.5, nNeurons + 0.5]);
        xlabel(ax, 'Time from onset (ms)');
        if e == 1
            ylabel(ax, 'Neuron (sorted by peak latency to first event)');
        else
            set(ax, 'YTickLabel', []);
        end
        title(ax, sprintf('%s (%d onsets)', events{e}, results.n_events(e)), ...
            'Interpreter', 'none', 'FontSize', style.title_font_size);
        box(ax, 'off');
    end

    cb = colorbar(ax);
    cb.Label.String = zLabel;

    sgtitle(sprintf('%s -- %d neurons, window %g..%g ms, colour clipped at |z| = %.1f', ...
        results.dataset_id, nNeurons, t(1), t(end), lim), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_DIVERGING Blue-white-red, symmetric about the midpoint.
function cmap = local_diverging()
    n = 128;
    half = linspace(0, 1, n)';
    lower = [half, half, ones(n, 1)];             % blue -> white
    upper = [ones(n, 1), flipud(half), flipud(half)]; % white -> red
    cmap = [lower; upper(2:end, :)];
end
