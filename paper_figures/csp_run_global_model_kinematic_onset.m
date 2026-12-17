%% CSP_RUN_GLOBAL_MODEL_KINEMATIC_ONSET Draw and save the global-model (PLS2) kinematics-vs-onset figure.
%
%   outPath = csp_run_global_model_kinematic_onset()
%   outPath = csp_run_global_model_kinematic_onset('close', false)
%
% Loads one explicit global_model_summary.tsv when supplied; otherwise auto-
% discovery is allowed only when exactly one candidate exists. Hands it to
% csp_fig_global_model_kinematic_onset.
% Needs both csp_run_kinematics_batch and csp_run_onset_batch to have run at
% least once, since the figure needs both a 'kinematics' and an 'onset' row
% per dataset -- whichever ran more recently already carries forward the
% other's rows, since every run merges with the latest snapshot before
% writing its own.
%
% Not dispatched through csp_make_all_figures: that pipeline loads a
% dataset-scoped Results artifact per manifest row, and this figure instead
% reads the cross-dataset global-model table -- a different artifact family,
% same reason as csp_run_kinematic_onset_correlation. See this figure's
% csp_paper_manifest.m row for the data it depends on.
%
% Saved under runs/group/ (not the disposable figures/ tree, root='runs' on
% csp_save_figure), same reasoning as csp_run_kinematic_onset_correlation: a
% cross-task view over one explicit global-model snapshot, not one run's own
% artifact, so it belongs next to runs/artifact_summary.md, in the 'group'
% subfolder reserved for that kind of cross-task view.
%
% OPTIONS
%   'style'                    csp_figure_style() struct (default csp_figure_style())
%   'close'                    true to close the figure after saving (default true)
%   'global_model_table_path'  explicit global_model_summary.tsv to read. Default
%                              '' allows auto-discovery only when exactly one
%                              candidate exists.
%
% Author: Antoine Valera

function outPath = csp_run_global_model_kinematic_onset(varargin)
    opts = csp_parse_options(struct('style', csp_figure_style(), 'close', true, ...
        'global_model_table_path', ''), ...
        'csp_run_global_model_kinematic_onset', varargin);

    p = csp_paths();
    latestPath = local_resolve_global_model_table_path(p.runsRoot, opts.global_model_table_path);

    importOpts = detectImportOptions(latestPath, 'FileType', 'text', 'Delimiter', '\t');
    textColumns = {'behaviour_set', 'dataset_id', 'mouse_id', 'recording_id', ...
        'condition', 'Mouse', 'Behavior', 'model_family', 'lag_model', ...
        'best_behaviour', 'ev_by_behaviour_percent'};
    importOpts = setvartype(importOpts, ...
        intersect(textColumns, importOpts.VariableNames, 'stable'), 'char');
    globalModelTable = readtable(latestPath, importOpts);
    fprintf('csp_run_global_model_kinematic_onset: reading %s\n', latestPath);

    figHandle = csp_fig_global_model_kinematic_onset(globalModelTable, opts.style);
    outPath = csp_save_figure(figHandle, 'fig06s1a_global_kinematic_onset_model', ...
        'root', 'runs', 'subdir', 'group', 'style', opts.style);
    if opts.close
        close(figHandle);
    end
end

%% LOCAL_RESOLVE_GLOBAL_MODEL_TABLE_PATH One explicit global-model table, or the only available one.
function tablePath = local_resolve_global_model_table_path(runsRoot, requestedPath)
    if ~isempty(requestedPath)
        tablePath = char(requestedPath);
        if ~isfile(tablePath)
            error('csp_run_global_model_kinematic_onset:tableNotFound', ...
                'Requested global_model_table_path does not exist: %s', tablePath);
        end
        return
    end

    copies = dir(fullfile(runsRoot, '*', 'tables', 'global_model_summary.tsv'));
    if isempty(copies)
        error('csp_run_global_model_kinematic_onset:noGlobalModelTable', ...
            ['No global_model_summary.tsv found under any run in %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], runsRoot);
    end
    if numel(copies) > 1
        paths = cellfun(@(f, n) fullfile(f, n), {copies.folder}, {copies.name}, ...
            'UniformOutput', false);
        error('csp_run_global_model_kinematic_onset:ambiguousGlobalModelTable', ...
            ['Multiple global_model_summary.tsv files exist under %s. Pass ' ...
             '''global_model_table_path'' explicitly:\n  %s'], ...
            runsRoot, strjoin(paths, '\n  '));
    end
    tablePath = fullfile(copies(1).folder, copies(1).name);
end
