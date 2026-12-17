%% CSP_RUN_KINEMATIC_ONSET_CORRELATION Draw and save the kinematics-vs-onset EV correlation figure.
%
%   outPath = csp_run_kinematic_onset_correlation()
%   outPath = csp_run_kinematic_onset_correlation('close', false)
%
% Loads one explicit Ref_table_*.mat when supplied; otherwise auto-discovery is
% allowed only when exactly one candidate exists. Hands it to
% csp_fig_kinematic_onset_correlation. Needs
% both csp_run_kinematics_batch and csp_run_onset_batch to have run at least
% once, since the figure reads columns only they write (PLS2_kin_*, PLS2_onset_*)
% -- whichever ran more recently already carries forward the other's columns,
% since every run reads the latest snapshot before adding its own.
%
% Not dispatched through csp_make_all_figures: that pipeline loads a
% dataset-scoped Results artifact per manifest row, and this figure instead
% reads the cross-dataset reference table -- a different artifact family. Run
% this function directly; see its csp_paper_manifest.m row for the data it
% depends on.
%
% Saved under runs/group/ (not the disposable figures/ tree, root='runs' on
% csp_save_figure): every point pools BOTH tasks' own PLS2 model for one
% neuron, so unlike a figure that merely reads across runs to axis-match
% itself (see csp_run_kinematic_group_map.m), there is no single task run
% that owns this content -- it belongs next to runs/artifact_summary.md
% rather than being tied to whichever run happened to be active when it was
% drawn, in the 'group' subfolder reserved for that kind of cross-task view.
%
% OPTIONS
%   'style'           csp_figure_style() struct (default csp_figure_style())
%   'close'           true to close the figure after saving (default true)
%   'ref_table_path'  explicit Ref_table_*.mat to read. Default '' allows
%                     auto-discovery only when exactly one candidate exists.
%
% Author: Antoine Valera

function outPath = csp_run_kinematic_onset_correlation(varargin)
    opts = csp_parse_options(struct('style', csp_figure_style(), 'close', true, ...
        'ref_table_path', ''), ...
        'csp_run_kinematic_onset_correlation', varargin);

    p = csp_paths();
    latestPath = local_resolve_ref_table_path(p.runsRoot, opts.ref_table_path);
    loaded = load(latestPath, 'No_SS_Cluster_ID_Table');
    refTable = loaded.No_SS_Cluster_ID_Table;
    fprintf('csp_run_kinematic_onset_correlation: reading %s\n', latestPath);

    figHandle = csp_fig_kinematic_onset_correlation(refTable, opts.style);
    outPath = csp_save_figure(figHandle, 'fig06d_kinematic_onset_correlation', ...
        'root', 'runs', 'subdir', 'group', 'style', opts.style);
    if opts.close
        close(figHandle);
    end
end

%% LOCAL_RESOLVE_REF_TABLE_PATH One explicit reference-table path, or the only available one.
function tablePath = local_resolve_ref_table_path(runsRoot, requestedPath)
    if ~isempty(requestedPath)
        tablePath = char(requestedPath);
        if ~isfile(tablePath)
            error('csp_run_kinematic_onset_correlation:refTableNotFound', ...
                'Requested ref_table_path does not exist: %s', tablePath);
        end
        return
    end

    copies = dir(fullfile(runsRoot, '*', 'tables', 'Ref_table_*.mat'));
    if isempty(copies)
        error('csp_run_kinematic_onset_correlation:noAugmentedTable', ...
            ['No Ref_table_*.mat found under any run in %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], runsRoot);
    end
    if numel(copies) > 1
        paths = cellfun(@(f, n) fullfile(f, n), {copies.folder}, {copies.name}, ...
            'UniformOutput', false);
        error('csp_run_kinematic_onset_correlation:ambiguousRefTable', ...
            ['Multiple Ref_table_*.mat files exist under %s. Pass ''ref_table_path'' ' ...
             'explicitly:\n  %s'], runsRoot, strjoin(paths, '\n  '));
    end
    tablePath = fullfile(copies(1).folder, copies(1).name);
end
