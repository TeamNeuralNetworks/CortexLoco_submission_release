%% CSP_FIG_KERNEL_PLS_AGREEMENT Most specifically encoded channel against preferred channel, by condition.
%
%   figHandle = csp_fig_kernel_pls_agreement(summary, confusion, style)
%
% SUMMARY and CONFUSION are csp_kernel_pls_agreement's outputs. One heatmap per
% condition: rows are each neuron's most specifically encoded channel (event
% kernel, largest significant unique variance), columns its preferred channel
% (PLS, largest significant explained variance), cells the number of neurons.
% The outlined diagonal is agreement. Each panel's title gives exact agreement
% against the chance level implied by the two marginals, Cohen's kappa, and
% agreement on body side and on swing versus stance (or, for joint-angle
% channels, on the joint), which can survive when the exact channel does not. The figure title adds the pooled numbers and how many
% PLS-significant neurons have no channel the kernel can call specific, split
% into those its whole model finds uncoupled and those coupled but not
% specific -- neurons that cannot appear in any matrix.
%
% Author: Antoine Valera

function figHandle = csp_fig_kernel_pls_agreement(summary, confusion, style)
    arguments
        summary table
        confusion struct
        style struct = csp_figure_style()
    end

    conditions = {'runway', 'ladder'};

    %% one heatmap per condition
    figHandle = csp_new_figure(style, 'Most specific vs preferred channel', 'double', 0.52);
    tl = tiledlayout(1, numel(conditions), 'Padding', 'compact', 'TileSpacing', 'compact');
    for c = 1:numel(conditions)
        ax = nexttile(tl, c);
        entry = confusion(strcmp({confusion.scope}, conditions{c}));
        row = summary(strcmp(summary.scope, conditions{c}), :);
        % A condition with no doubly significant neuron gets a labelled blank
        % panel rather than an empty matrix that reads as zero agreement.
        if isempty(entry) || isempty(row) || sum(entry.counts(:)) == 0
            axis(ax, 'off');
            title(ax, sprintf('%s: no neuron significant in both models', ...
                local_condition_label(conditions{c})), ...
                'FontSize', style.title_font_size, 'FontWeight', 'normal');
            continue
        end
        local_draw_matrix(ax, entry.counts, entry.labels, style);
        title(ax, local_panel_title(conditions{c}, row), ...
            'FontSize', style.title_font_size, 'FontWeight', 'normal', 'Interpreter', 'tex');
    end

    %% shared axis labels and the pooled headline
    xlabel(tl, 'Preferred channel (PLS, largest EV)', 'FontSize', style.font_size);
    ylabel(tl, 'Most specific channel (event kernel, largest unique EV)', 'FontSize', style.font_size);
    pooled = summary(strcmp(summary.scope, 'pooled'), :);
    if ~isempty(pooled)
        % Both kinds of excluded neuron are counted: those the kernel finds
        % uncoupled, and those coupled but with no channel it can call specific.
        excluded = pooled.n_coupled_not_specific + pooled.n_not_coupled;
        title(tl, sprintf(['Pooled: %d neurons compared, exact %.0f%% (chance %.0f%%), \\kappa = %.2f\n' ...
            '%d of %d PLS-significant neurons have no specific kernel channel ' ...
            '(%d not coupled, %d coupled but not specific)'], pooled.n_compared, ...
            100 * pooled.exact_agreement, 100 * pooled.exact_chance, pooled.kappa, ...
            excluded, pooled.n_preferred_sig, pooled.n_not_coupled, pooled.n_coupled_not_specific), ...
            'FontSize', style.title_font_size, 'Interpreter', 'tex');
    end
end

%% LOCAL_DRAW_MATRIX Count heatmap with every cell annotated and the diagonal outlined.
function local_draw_matrix(ax, counts, labels, style)
    nLabels = numel(labels);
    imagesc(ax, counts);
    % White for empty cells ramping to the project's teal for the fullest one.
    ramp = linspace(0, 1, 64)';
    colormap(ax, (1 - ramp) * [1 1 1] + ramp * [0.06 0.40 0.43]);
    clim(ax, [0, max(1, max(counts(:)))]);
    axis(ax, 'image');
    set(ax, 'XTick', 1:nLabels, 'XTickLabel', labels, 'YTick', 1:nLabels, 'YTickLabel', labels, ...
        'TickLength', [0 0], 'FontSize', style.font_size - 1, 'TickLabelInterpreter', 'none');
    hold(ax, 'on');

    % Counts in every cell, light text on dark cells so each stays readable.
    for i = 1:nLabels
        for j = 1:nLabels
            dark = counts(i, j) > 0.6 * max(counts(:));
            text(ax, j, i, sprintf('%d', counts(i, j)), 'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'middle', 'FontSize', style.font_size, ...
                'Color', [1 1 1] * dark);
        end
    end

    % Outline the diagonal: those cells are the neurons whose two choices agree.
    for i = 1:nLabels
        rectangle(ax, 'Position', [i - 0.5, i - 0.5, 1, 1], 'EdgeColor', [0 0 0], 'LineWidth', 1.2);
    end
end

%% LOCAL_PANEL_TITLE Condition, n, and the three agreement levels against their chance.
function txt = local_panel_title(condition, row)
    % Three short lines: at half the figure width, two long ones run into the
    % neighbouring panel's title.
    % The third grouping is swing/stance for onset channels, the joint for
    % joint-angle channels; a summary predating same_joint_* is onset-only.
    groupName = 'swing/stance';
    groupAgree = row.same_phase_agreement;
    groupChance = row.same_phase_chance;
    if ~isfinite(groupAgree) && ismember('same_joint_agreement', row.Properties.VariableNames) ...
            && isfinite(row.same_joint_agreement)
        groupName = 'joint';
        groupAgree = row.same_joint_agreement;
        groupChance = row.same_joint_chance;
    end
    txt = sprintf(['%s (n = %d)\nexact %.0f%% (chance %.0f%%), \\kappa = %.2f\n' ...
        'side %.0f%% (%.0f%%), %s %.0f%% (%.0f%%)'], ...
        local_condition_label(condition), row.n_compared, ...
        100 * row.exact_agreement, 100 * row.exact_chance, row.kappa, ...
        100 * row.same_side_agreement, 100 * row.same_side_chance, ...
        groupName, 100 * groupAgree, 100 * groupChance);
end

%% LOCAL_CONDITION_LABEL Title-cased condition label.
function label = local_condition_label(condition)
    label = [upper(condition(1)), condition(2:end)];
end
