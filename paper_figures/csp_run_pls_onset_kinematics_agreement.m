%% CSP_RUN_PLS_ONSET_KINEMATICS_AGREEMENT Draw and save the onset-vs-kinematics PLS2 agreement pie.
%
%   outPath = csp_run_pls_onset_kinematics_agreement()
%   outPath = csp_run_pls_onset_kinematics_agreement('close', false)
%
% Loads one explicit Ref_table_*.mat when supplied; otherwise auto-discovery
% is allowed only when exactly one candidate exists. Hands it to
% csp_fig_pls_onset_kinematics_agreement. Needs both csp_run_kinematics_batch
% and csp_run_onset_batch to have run at least once, since the figure reads
% columns only they write (PLS2_kin_*, PLS2_onset_*).
%
% Saved under runs/group/ (not the disposable figures/ tree, root='runs' on
% csp_save_figure) for the same reason as csp_run_kinematic_onset_correlation.m:
% this pools across every dataset's own PLS2 model, so no single task run owns
% this content.
%
% OPTIONS
%   'style'           csp_figure_style() struct (default csp_figure_style())
%   'close'           true to close the figure after saving (default true)
%   'ref_table_path'  explicit Ref_table_*.mat to read. Default '' allows
%                     auto-discovery only when exactly one candidate exists.
%
% Author: Antoine Valera

function outPath = csp_run_pls_onset_kinematics_agreement(varargin)
    opts = csp_parse_options(struct('style', csp_figure_style(), 'close', true, ...
        'ref_table_path', ''), ...
        'csp_run_pls_onset_kinematics_agreement', varargin);

    p = csp_paths();
    latestPath = local_resolve_ref_table_path(p.runsRoot, opts.ref_table_path);
    loaded = load(latestPath, 'No_SS_Cluster_ID_Table');
    refTable = loaded.No_SS_Cluster_ID_Table;
    fprintf('csp_run_pls_onset_kinematics_agreement: reading %s\n', latestPath);

    figHandle = csp_fig_pls_onset_kinematics_agreement(refTable, opts.style);
    outPath = csp_save_figure(figHandle, 'fig_pls_onset_kinematics_agreement', ...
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
            error('csp_run_pls_onset_kinematics_agreement:refTableNotFound', ...
                'Requested ref_table_path does not exist: %s', tablePath);
        end
        return
    end

    copies = dir(fullfile(runsRoot, '*', 'tables', 'Ref_table_*.mat'));
    if isempty(copies)
        error('csp_run_pls_onset_kinematics_agreement:noAugmentedTable', ...
            ['No Ref_table_*.mat found under any run in %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], runsRoot);
    end
    if numel(copies) > 1
        paths = cellfun(@(f, n) fullfile(f, n), {copies.folder}, {copies.name}, ...
            'UniformOutput', false);
        error('csp_run_pls_onset_kinematics_agreement:ambiguousRefTable', ...
            ['Multiple Ref_table_*.mat files exist under %s. Pass ''ref_table_path'' ' ...
             'explicitly:\n  %s'], runsRoot, strjoin(paths, '\n  '));
    end
    tablePath = fullfile(copies(1).folder, copies(1).name);
end
