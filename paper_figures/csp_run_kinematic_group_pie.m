%% CSP_RUN_KINEMATIC_GROUP_PIE Restore Fig. 6E kinematic group pies from saved PLS results.
%
%   report = csp_run_kinematic_group_pie(resultsRoot, datasetIds)
%   report = csp_run_kinematic_group_pie(resultsRoot, datasetIds, 'close', false)
%
% RESULTSROOT is a completed kinematics batch's data folder (the
% report.results_root returned by csp_run_kinematics_batch).  This function
% only loads its existing PLS Results artifacts; it never recomputes a model.
% It writes one Fig. 6E channel-preference pie summary per available condition
% under that run's figures/condition/<condition>/ folder.

function report = csp_run_kinematic_group_pie(resultsRoot, datasetIds, varargin)
    arguments
        resultsRoot (1,:) char
        datasetIds cell
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('style', csp_figure_style(), 'close', true), ...
        'csp_run_kinematic_group_pie', varargin);

    results = local_gather_kinematics(resultsRoot, datasetIds);
    conditions = unique(cellfun(@(r) lower(char(r.condition)), results, ...
        'UniformOutput', false), 'stable');
    outPaths = struct('runway', '', 'ladder', '');
    for i = 1:numel(conditions)
        condition = conditions{i};
        if ~ismember(condition, {'runway', 'ladder'})
            error('csp_run_kinematic_group_pie:unknownCondition', ...
                'Expected Runway or Ladder Results, received ''%s''.', condition);
        end
        fh = csp_fig_kinematic_group_pie(results, opts.style, 'condition', condition);
        outPaths.(condition) = csp_save_figure(fh, ...
            'fig06e_kinematic_channel_preference_summary', ...
            'subdir', fullfile('condition', condition), 'style', opts.style);
        if opts.close
            close(fh);
        end
    end
    report = struct('out_paths', outPaths);
end

function results = local_gather_kinematics(resultsRoot, datasetIds)
    results = cell(1, numel(datasetIds));
    for i = 1:numel(datasetIds)
        matches = dir(fullfile(resultsRoot, 'pls', datasetIds{i}, '*', 'results.mat'));
        if isempty(matches)
            error('csp_run_kinematic_group_pie:missingKinematicsResult', ...
                'No kinematics PLS result for %s under %s.', datasetIds{i}, resultsRoot);
        end
        if numel(matches) > 1
            paths = cellfun(@fullfile, {matches.folder}, {matches.name}, ...
                'UniformOutput', false);
            error('csp_run_kinematic_group_pie:ambiguousKinematicsResult', ...
                'Multiple kinematics PLS results for %s:\n  %s', ...
                datasetIds{i}, strjoin(paths, '\n  '));
        end
        results{i} = csp_load_artifact(fullfile(matches(1).folder, matches(1).name), ...
            csp_results_schema('pls'));
    end
end
