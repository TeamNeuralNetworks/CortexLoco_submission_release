%% CSP_FIG_GLOBAL_MODEL_KINEMATIC_ONSET Population PLS2 EV: kinematics against onset, one panel per lag model.
%
%   figHandle = csp_fig_global_model_kinematic_onset(globalModelTable, style)
%
% One point per dataset, one panel per lag model (zero_lag, optimal_lag,
% all_lag) -- the three "global models" csp_export_global_model_table.m
% reports. Each point is that dataset's population PLS2 mean EV (mean across
% every behaviour output), plotted for the kinematics run against the onset
% run. Unlike the per-neuron comparison (csp_fig_kinematic_onset_correlation),
% there is no significance to colour by here: csp_export_global_model_table's
% own docstring is explicit that population EV has no null anywhere in this
% codebase, so these are descriptive-only.
%
% GLOBALMODELTABLE is an already-loaded copy of global_model_summary.tsv (see
% csp_run_global_model_kinematic_onset.m, which loads the latest one and
% calls this). This function itself never loads or computes.
%
% Author: Antoine Valera

function figHandle = csp_fig_global_model_kinematic_onset(globalModelTable, style)
    arguments
        globalModelTable table
        style struct
    end

    required = {'behaviour_set', 'dataset_id', 'model_family', 'lag_model', 'mean_ev_percent'};
    missing = required(~ismember(required, globalModelTable.Properties.VariableNames));
    if ~isempty(missing)
        error('csp_fig_global_model_kinematic_onset:missingColumns', ...
            ['global_model_summary.tsv is missing %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], strjoin(missing, ', '));
    end

    isPls2 = strcmp(globalModelTable.model_family, 'PLS2');
    lagModels = {'zero_lag', 'optimal_lag', 'all_lag'};
    panelTitles = {'Zero-lag', 'Optimal-lag', 'All-lag'};

    dotColor = csp_colors(1);

    figHandle = csp_new_figure(style, 'Global-model PLS2 EV: kinematics vs onset', 'double', 0.4);
    tl = tiledlayout(figHandle, 1, numel(lagModels), 'Padding', 'compact', 'TileSpacing', 'compact');

    for i = 1:numel(lagModels)
        onsetRows = globalModelTable(isPls2 & strcmp(globalModelTable.lag_model, lagModels{i}) & ...
            strcmp(globalModelTable.behaviour_set, 'onset'), {'dataset_id', 'mean_ev_percent'});
        kinRows = globalModelTable(isPls2 & strcmp(globalModelTable.lag_model, lagModels{i}) & ...
            strcmp(globalModelTable.behaviour_set, 'kinematics'), {'dataset_id', 'mean_ev_percent'});

        %% pair by dataset_id -- only datasets with both an onset and a kinematics run this lag model
        [sharedIds, oi, ki] = intersect(onsetRows.dataset_id, kinRows.dataset_id, 'stable');
        onsetEv = onsetRows.mean_ev_percent(oi);
        kinEv = kinRows.mean_ev_percent(ki);
        n = numel(sharedIds);

        ax = nexttile(tl, i);
        hold(ax, 'on');
        scatter(ax, kinEv, onsetEv, 32, dotColor, 'filled', 'MarkerFaceAlpha', 0.8);

        if n >= 3
            [r, pValue] = corr(kinEv, onsetEv, 'Type', 'Spearman', 'rows', 'complete');
            corrText = sprintf('Spearman r = %.2f, p = %.3g, n = %d', r, pValue, n);
        else
            corrText = sprintf('n = %d (too few for a correlation)', n);
        end

        xlabel(ax, 'Kinematics PLS2 mean EV (%)');
        if i == 1
            ylabel(ax, 'Onset PLS2 mean EV (%)');
        end
        title(ax, sprintf('%s\n%s', panelTitles{i}, corrText), ...
            'Interpreter', 'none', 'FontSize', style.title_font_size);
        axis(ax, 'square'); box(ax, 'off');
    end
end
