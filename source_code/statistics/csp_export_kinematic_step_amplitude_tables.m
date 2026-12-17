%% CSP_EXPORT_KINEMATIC_STEP_AMPLITUDE_TABLES Write the step-amplitude analysis to the run's tables folder.
%
%   out = csp_export_kinematic_step_amplitude_tables(T, groupStats)
%   out = csp_export_kinematic_step_amplitude_tables(T, groupStats, 'save', false)
%
% The step-amplitude analysis used to leave only figures behind, so the
% numbers under them -- every per-step real and predicted amplitude, every
% pair's correlation, and the population tests -- could only be recovered by
% refitting the model. This writes all three next to the run's other tables:
%
%   kinematic_step_amplitude_steps.tsv    T: one row per dataset x neuron x
%                                         behaviour x step
%   kinematic_step_amplitude_pairs.tsv    groupStats: one row per pair, with
%                                         r, p_value, pred_rel_var, n_steps,
%                                         ev and condition
%   kinematic_step_amplitude_summary.tsv  csp_kinematic_step_amplitude_summary:
%                                         one row per scope (pooled, then each
%                                         condition)
%
% Unlike global_model_summary.tsv nothing is inherited from earlier runs. The
% analysis refits from scratch each time, so a run's three files describe
% exactly that run's pairs and there is nothing meaningful to merge.
%
% OPTIONS
%   'tables_root'  where the files go. Defaults to csp_paths().tablesRoot,
%                  which csp_begin_run redirects to runs/<run_id>/tables/ for
%                  a batch run
%   'alpha'        tracking threshold handed to the summary (default 0.05,
%                  the threshold the stats figure uses)
%   'save'         false to build the summary without writing (default true)
%
% OUTPUT (struct)
%   summary                                the summary table
%   steps_path, pairs_path, summary_path   written paths, '' when save is false
%
% Author: Antoine Valera

function out = csp_export_kinematic_step_amplitude_tables(T, groupStats, varargin)
    arguments
        T table
        groupStats table
    end
    arguments (Repeating)
        varargin
    end

    p = csp_paths();
    opts = csp_parse_options(struct('tables_root', p.tablesRoot, 'alpha', 0.05, 'save', true), ...
        'csp_export_kinematic_step_amplitude_tables', varargin);

    %% summarise the pairs
    summary = csp_kinematic_step_amplitude_summary(groupStats, 'alpha', opts.alpha);
    out = struct('summary', summary, 'steps_path', '', 'pairs_path', '', 'summary_path', '');
    if ~opts.save
        return
    end

    %% write the three tables side by side
    root = char(opts.tables_root);
    if ~isfolder(root)
        mkdir(root);
    end
    out.steps_path = fullfile(root, 'kinematic_step_amplitude_steps.tsv');
    out.pairs_path = fullfile(root, 'kinematic_step_amplitude_pairs.tsv');
    out.summary_path = fullfile(root, 'kinematic_step_amplitude_summary.tsv');
    writetable(T, out.steps_path, 'FileType', 'text', 'Delimiter', '\t');
    writetable(groupStats, out.pairs_path, 'FileType', 'text', 'Delimiter', '\t');
    writetable(summary, out.summary_path, 'FileType', 'text', 'Delimiter', '\t');
    fprintf('csp_export_kinematic_step_amplitude_tables: %d steps, %d pairs -> %s\n', ...
        height(T), height(groupStats), root);
end
