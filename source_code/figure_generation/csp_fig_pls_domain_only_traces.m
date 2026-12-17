%% CSP_FIG_PLS_DOMAIN_ONLY_TRACES One panel per neuron: real vs predicted trace, one domain only.
%
%   figHandles = csp_fig_pls_domain_only_traces(records, domainLabel, style)
%   figHandles = csp_fig_pls_domain_only_traces(records, domainLabel, style, 'panels_per_page', 12)
%
% One panel per RECORDS entry: that neuron's own individual PLS2 model
% (csp_kinematic_step_trace.m -- refit on just that one neuron, not the
% joint/population model), real trace in black against held-out predicted
% trace in colour, over the most-varied physically-contiguous window of
% complete steps. This is the trace behind csp_fig_pls_onset_kinematics_agreement's
% "Onset only" / "Kinematics only" slices: for a neuron in one of those
% categories, only ONE of the two domains (onset step events, or continuous
% kinematics) is significant, so only that domain has a real prediction worth
% showing -- DOMAINLABEL names which one RECORDS was built from, purely for
% the title/colour, since the records themselves are domain-agnostic
% (csp_kinematic_step_trace's output shape is the same regardless of what
% behaviour set built the design it refit).
%
% RECORDS is built by csp_run_pls_domain_only_examples; each element needs
% csp_kinematic_step_trace's own output fields (cluster_id, behaviour, ev,
% time_ms, real, predicted, step_boundaries_ms) plus dataset_id, mouse_id.
%
% Author: Antoine Valera

function figHandles = csp_fig_pls_domain_only_traces(records, domainLabel, style, varargin)
    arguments
        records
        domainLabel (1, :) char
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('panels_per_page', 12), ...
        'csp_fig_pls_domain_only_traces', varargin);

    if isempty(records)
        error('csp_fig_pls_domain_only_traces:noRecords', 'RECORDS is empty.');
    end

    switch lower(domainLabel)
        case 'onset'
            traceColor = [0.20, 0.47, 0.80];
        case 'kinematics'
            traceColor = [0.88, 0.53, 0.20];
        otherwise
            traceColor = [0.30, 0.30, 0.30];
    end

    nPanels = numel(records);
    nCols = min(4, opts.panels_per_page);
    nRows = ceil(opts.panels_per_page / nCols);
    nPages = ceil(nPanels / opts.panels_per_page);
    figHandles = gobjects(1, nPages);

    for page = 1:nPages
        first = (page - 1) * opts.panels_per_page + 1;
        last = min(page * opts.panels_per_page, nPanels);
        pageRecords = records(first:last);

        figHandles(page) = csp_new_figure(style, ...
            sprintf('%s-only example traces page %d', domainLabel, page), 'double', 0.75);
        tl = tiledlayout(figHandles(page), nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'compact');

        for k = 1:numel(pageRecords)
            ax = nexttile(tl, k);
            local_panel(ax, pageRecords(k), traceColor, style);
        end

        title(tl, sprintf( ...
            '%s only -- real (black) vs held-out predicted (colour) trace, one neuron''s own PLS2 model [page %d/%d, %d-%d of %d]', ...
            domainLabel, page, nPages, first, last, nPanels), ...
            'Interpreter', 'none', 'FontSize', style.title_font_size);
    end
end

%% LOCAL_PANEL One neuron's real-vs-predicted trace, its own chosen window.
function local_panel(ax, rec, traceColor, style)
    hold(ax, 'on');
    plot(ax, rec.time_ms, rec.real, '-', 'Color', [0.10, 0.10, 0.10], 'LineWidth', 1.0);
    plot(ax, rec.time_ms, rec.predicted, '-', 'Color', traceColor, 'LineWidth', 1.0);
    for b = rec.step_boundaries_ms(:)'
        xline(ax, b, 'Color', [0.85, 0.85, 0.85], 'LineWidth', 0.4);
    end
    xlim(ax, [rec.time_ms(1), rec.time_ms(end)]);
    box(ax, 'off');
    title(ax, sprintf('%s #%d | %s\nheld-out EV = %.1f%%', ...
        rec.mouse_id, rec.cluster_id, rec.behaviour, 100 * rec.ev), ...
        'Interpreter', 'none', 'FontSize', max(5, style.font_size - 2), 'FontWeight', 'normal');
    xlabel(ax, 'Time (ms)', 'FontSize', max(4, style.font_size - 2));
end
