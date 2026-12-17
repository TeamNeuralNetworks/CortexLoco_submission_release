%% CSP_FIG_PAIRED_SANKEY Fate of the neurons recorded in both tasks: locked or not in the runway, then in the ladder.
%
%   figHandle = csp_fig_paired_sankey(out, style)
%   figHandle = csp_fig_paired_sankey(out, style, 'measure', 'event', 'population', 'optotagged')
%
% OUT is the output of csp_phase_comparison (this function only draws). Two bars,
% runway on the left and ladder on the right, each split into locked and not locked
% neurons, joined by bands whose height is the number of neurons that go from one
% category to the other. MEASURE is 'phase' (phase locked, green) or 'event' (event
% locked, purple); POPULATION is 'all' or 'optotagged'. The counts come from
% out.paired.flows, which pairs neurons on (recording, cluster id).
%
% The diagram itself is drawn by sankey_alluvialflow and sankey_yheight, kept
% unchanged in this folder's private/ directory (copied from
% legacy_code/functions/Sankey; their readme says they improve on the MATLAB
% File Exchange "alluvial flow diagram", entry 66746).
%
% Author: Charlotte Bichara

function figHandle = csp_fig_paired_sankey(out, style, opts)
    arguments
        out struct
        style struct
        opts.measure (1,1) string {mustBeMember(opts.measure, ["phase", "event"])} = "phase"
        opts.population (1,1) string {mustBeMember(opts.population, ["all", "optotagged"])} = "all"
    end

    %% the 2 x 2 flow matrix: rows runway (locked, not), columns ladder (locked, not)
    F = out.paired.flows;
    F = F(F.measure == opts.measure & F.population == opts.population, :);
    flow = [F.n(1), F.n(2); F.n(3), F.n(4)];
    runwayTotals = sum(flow, 2)';
    ladderTotals = sum(flow, 1);

    %% colours: the locked segment in the measure's colour, the rest in grey
    if opts.measure == "phase"
        locked = [style.task_colors.runway; style.task_colors.ladder];
    else
        locked = [0.88 0.42 0.88; 0.62 0.27 0.58];
    end
    runwayColors = [locked(1, :); 0.80 0.80 0.80];
    ladderColors = [locked(2, :); 0.60 0.60 0.60];

    %% draw the diagram
    figHandle = csp_new_figure(style, 'Paired neurons', 'single', 1);
    ax = axes(figHandle);
    hold(ax, 'on');
    barWidth = 25;                                        % line width of the two bars, as in the script
    yMax = sankey_yheight(runwayTotals, ladderTotals);
    sankey_alluvialflow(runwayTotals, ladderTotals, flow, 0, 1, [], yMax, ...
        runwayColors, ladderColors, barWidth, [0.7 0.7 0.7]);

    %% make the bands opaque with a white outline
    % sankey_alluvialflow draws each band at FaceAlpha 0.4, and where two bands
    % cross the overlap is darker; in the vector file those overlaps are separate
    % shapes that cannot be removed. Each band is redrawn opaque, in the colour it
    % showed over the white background, with a white outline so that each band can
    % still be followed through a crossing (e.g. the ones that stay locked versus
    % the ones that become not locked).
    bandAlpha = 0.4;
    flowGrey = 1 - bandAlpha * (1 - 0.7);                 % 0.7 grey at alpha 0.4 over white
    bands = findobj(ax, 'Type', 'patch');
    set(bands, 'FaceAlpha', 1, 'FaceColor', [flowGrey flowGrey flowGrey], ...
        'EdgeColor', 'w', 'LineWidth', 1.5);

    %% labels: category totals beside the bars, the count of each band at its start, task names below
    names = {'locked', 'not locked'};
    tops = local_tops(runwayTotals);
    for k = 1:2
        text(ax, -0.14, local_centres(runwayTotals, k), sprintf('%s\n%d', names{k}, runwayTotals(k)), ...
            'HorizontalAlignment', 'right');
        text(ax, 1.14, local_centres(ladderTotals, k), sprintf('%s\n%d', names{k}, ladderTotals(k)), ...
            'HorizontalAlignment', 'left');
        for j = 1:2
            if flow(k, j) > 0
                text(ax, 0.22, tops(k) + sum(flow(k, 1:j - 1)) + flow(k, j) / 2, sprintf('%d', flow(k, j)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
            end
        end
    end
    text(ax, 0, 1.03 * yMax, 'Runway', 'HorizontalAlignment', 'center', 'FontWeight', 'bold');
    text(ax, 1, 1.03 * yMax, 'Ladder', 'HorizontalAlignment', 'center', 'FontWeight', 'bold');
    xlim(ax, [-0.8 1.8]);
    ylim(ax, [-0.02 * yMax, 1.1 * yMax]);
    title(ax, sprintf('%s locked, %s pairs (n = %d)', opts.measure, opts.population, sum(flow(:))), ...
        'FontSize', style.title_font_size);
end

%% LOCAL_TOPS Top of each category of one bar, with the diagram's 10 % gaps between categories.
function tops = local_tops(totals)
    gap = 0.10 * sum(totals) / (numel(totals) - 1);
    tops = [0 cumsum(totals(1:end - 1))] + (0:numel(totals) - 1) * gap;
end

%% LOCAL_CENTRES Vertical centre of category K of one bar.
function y = local_centres(totals, k)
    tops = local_tops(totals);
    y = tops(k) + totals(k) / 2;
end
