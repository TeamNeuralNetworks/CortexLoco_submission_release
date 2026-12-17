%% CSP_PLOT_SYNTHETIC_VERDICT Scorecard: what each analysis concluded, against what was true.
%
%   figHandle = csp_plot_synthetic_verdict(demo, style)
%
% Two analyses across, two gaits down. Every cell is one (neuron, channel)
% score, normalised within its row, so the question asked is always "did this
% concentrate on the right channel" and never "which produces bigger numbers" --
% the two run in opposite directions and their units are not comparable. The
% black outline marks the channel that was actually simulated; neurons with no
% correct answer carry no outline, and the label beside each row says whether
% the phase/time gate would have let you read that row at all.
%
% TOP ROW, a gait with variable cycle duration and jittered events. The lag scan
% spreads across all four channels for every driven neuron and still names a
% winner for the phase-locked ones, where no winner exists. The kernel model's
% unique variance concentrates on the outlined cell for the time-locked neurons
% and thins out for the phase-locked ones, whose shared fraction is printed
% beside them.
%
% BOTTOM ROW, the rigid control: identical cycles, no jitter, no orphans. There
% is now genuinely no information distinguishing the channels, and no
% short-against-long contrast with which to run the gate either. The right
% behaviour is to say so. The lag scan panel is indistinguishable from noise yet
% still names a winner in every row; the kernel panel goes flat and its shared
% fraction goes to ~100%, which is the model reporting that the question has no
% answer in this recording.
%
% The bottom row is the one to look at hardest. A method that cannot fail
% visibly on data containing no signal cannot be trusted to have succeeded on
% data that does.
%
% Author: Charlotte Bichara, Antoine Valera

function figHandle = csp_plot_synthetic_verdict(demo, style)
    arguments
        demo struct
        style struct = csp_figure_style()
    end

    hasControl = isfield(demo, 'control') && ~isempty(demo.control);
    nRows = 1 + double(hasControl);

    figHandle = csp_new_figure(style, 'Synthetic: the verdict', 'double', ...
        0.34 * nRows + 0.14);
    layout = tiledlayout(figHandle, nRows, 2, 'Padding', 'compact', ...
        'TileSpacing', 'compact');

    local_row(layout, demo, 'variable gait', style, true);
    if hasControl
        local_row(layout, demo.control, 'rigid control', style, false);
    end

    sgtitle(layout, ['Rows normalised within analysis; outline = the channel ' ...
        'that was simulated'], 'FontSize', style.title_font_size);
end

%% LOCAL_ROW One gait: the lag scan and the kernel partition, on a common neuron order.
function local_row(layout, result, rowLabel, style, hideXLabels)
    truth = result.truth;
    trueIdx = local_true_channel(truth);

    local_panel(nexttile(layout), result.raw.best_ev, truth, trueIdx, ...
        sprintf('%s -- lag scan (peak EV)', rowLabel), style, true, hideXLabels, ...
        [], result.gate);

    local_panel(nexttile(layout), result.kernel.unique_ev, truth, trueIdx, ...
        sprintf('%s -- kernel unique R^2, and %% shared', rowLabel), style, ...
        false, hideXLabels, result.kernel.shared_fraction, result.gate);
end

%% LOCAL_PANEL One analysis's scores as a neuron x channel image, row-normalised.
function local_panel(ax, scores, truth, trueIdx, titleText, style, ...
        showNeuronLabels, hideXLabels, sharedFraction, gate)
    [N, B] = size(scores);

    % Normalise each row by its own largest POSITIVE score. A row with nothing
    % positive in it -- the unrelated neuron, or anything in the rigid control --
    % stays blank rather than being stretched until its noise looks like structure.
    normalised = zeros(N, B);
    for n = 1:N
        top = max(scores(n, :), [], 'omitnan');
        if isfinite(top) && top > 0
            normalised(n, :) = max(0, scores(n, :)) / top;
        end
    end

    imagesc(ax, normalised, [0 1]);
    colormap(ax, local_colormap());
    hold(ax, 'on');

    %% outline the channel that was actually simulated
    for n = 1:N
        if ~isfinite(trueIdx(n)); continue; end
        b = trueIdx(n);
        plot(ax, b + [-0.5 0.5 0.5 -0.5 -0.5], n + [-0.5 -0.5 0.5 0.5 -0.5], ...
            '-', 'Color', [0 0 0], 'LineWidth', 1.6);
    end

    %% the gate's call, and the shared fraction where there is one
    rightMargin = 2.4;
    for n = 1:N
        label = gate.label{n};
        if strcmp(label, 'time-locked')
            color = [0.15 0.15 0.15];
        elseif strcmp(label, 'phase-locked')
            color = [0.55 0.20 0.65];
        else
            color = [0.70 0.70 0.70];
        end
        text(ax, B + 0.6, n, label, 'HorizontalAlignment', 'left', ...
            'FontSize', max(5, style.font_size - 2), 'Color', color);
        if ~isempty(sharedFraction) && isfinite(sharedFraction(n))
            % The bare number, with the word carried by the panel title: spelled
            % out on every row it runs off the right edge of the axes.
            text(ax, B + rightMargin, n, sprintf('%.0f%%', ...
                100 * sharedFraction(n)), 'HorizontalAlignment', 'left', ...
                'FontSize', max(5, style.font_size - 2), 'Color', [0.35 0.35 0.35]);
            rightEdge = B + rightMargin + 1.2;
        else
            rightEdge = B + rightMargin;
        end
    end
    xlim(ax, [0.5, rightEdge]);

    set(ax, 'XTick', 1:B, 'XTickLabel', truth.behaviours, ...
        'YTick', 1:N, 'TickLabelInterpreter', 'none', ...
        'FontSize', max(5, style.font_size - 2));
    if hideXLabels
        set(ax, 'XTickLabel', []);
    else
        xtickangle(ax, 30);
    end
    if showNeuronLabels
        set(ax, 'YTickLabel', truth.neuron_names);
    else
        set(ax, 'YTickLabel', []);
    end
    title(ax, titleText, 'FontWeight', 'normal', 'FontSize', style.font_size, ...
        'Interpreter', 'tex');
end

%% LOCAL_TRUE_CHANNEL Which channel each simulated neuron was driven by, NaN when none.
function idx = local_true_channel(truth)
    idx = nan(numel(truth.neuron_names), 1);
    for n = 1:numel(truth.neuron_answer)
        answer = truth.neuron_answer{n};
        % A phase-locked neuron and the unrelated one have no correct channel by
        % construction, and must not be given one: the panel would then reward an
        % analysis for guessing.
        if startsWith(answer, 'none'); continue; end
        hit = find(strcmp(truth.behaviours, answer), 1);
        if ~isempty(hit); idx(n) = hit; end
    end
end

%% LOCAL_COLORMAP White through to a single saturated hue, so zero reads as absent.
function cmap = local_colormap()
    steps = linspace(0, 1, 256)';
    top = [0.05 0.25 0.45];
    cmap = 1 - steps .* (1 - top);
end
