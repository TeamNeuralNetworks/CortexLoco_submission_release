%% CSP_RUN_KINEMATIC_GROUP_MAP Draw and save the kinematics AND onset group maps, axis-matched to Fig. 5D.
%
%   report = csp_run_kinematic_group_map(resultsRoot, datasetIds)
%   report = csp_run_kinematic_group_map(resultsRoot, datasetIds, 'close', false)
%
% RESULTSROOT is this call's own kinematics results_root (csp_run_analysis_set's
% report.results_root), so the kinematics side always comes from THIS run, never
% a stale one picked up by searching across every run folder. DATASETIDS is the
% resolved dataset list this kinematics sweep covered (csp_resolve_datasets'
% output), used only to split into runway/ladder and to restrict which
% datasets' results get pooled per condition.
%
% For each condition present in DATASETIDS, draws csp_fig_kinematic_group_map
% twice: once from this run's own kinematics PLS results (the "kinematics
% group map"), and once from the matching condition's ONSET PLS results (the
% "onset group map", one dot per step event instead of per kinematic target)
% -- an explicit onset results_root when supplied, otherwise the unique onset
% results available across every run folder. Ambiguity or missing coverage is
% an error, not a silent "latest" fallback. Both are axis-matched to a live
% render of csp_fig_population_map (Fig. 5D's own draw function) over those
% same onset results, so all three can be overlaid directly.
%
% Each side is saved into the run folder its OWN data actually came from, not
% wherever this call happens to execute: the kinematics-side figures (fig06e_
% kinematic_group_map*) land under THIS call's own figures/condition/<condition>/,
% while the onset-side figures (fig06e_onset_group_map*) land under the onset
% run's figures/condition/<condition>/ instead -- even when this whole function
% is running inside the kinematics run's own csp_begin_run session (the normal
% case, called from csp_run_kinematics_batch). See local_save_into_run for how.
% Despite reading across two runs, every individual figure this draws is about
% one task's own data -- there is no genuinely cross-task figure here to keep
% top-level under runs/ itself.
%
% Called from csp_run_kinematics_batch (so csp_demo_all/every future
% kinematics sweep produces this automatically) as well as standalone, same
% pattern as csp_run_kinematic_step_amplitude.
%
% OPTIONS
%   'style'               csp_figure_style() struct (default csp_figure_style())
%   'close'               true to close each figure after saving (default true)
%   'onset_results_root'  explicit onset batch results_root (report.results_root)
%                         to use for the onset side. Default '' allows auto-
%                         discovery only when exactly one matching onset result
%                         exists per dataset.
%
% Also draws each side's all-significant-pairs supplement
% (csp_fig_kinematic_group_map_all_significant): the same per-behaviour median
% dot, but pooling every significant neuron x behaviour PAIR into it instead
% of collapsing each neuron down to its single best channel first. Same axis
% match, same save location, alongside the companion figure it supplements.
%
% And, from that same all-significant pool, a one-row-per-behaviour lag
% histogram (csp_fig_group_lag_histogram, mode='all_significant'): each row
% is that behaviour's own lag distribution plus its mean/median/EV-weighted
% mean dotted lines, viewing the same pairs as a distribution rather than one
% dot each. Same split (fig06e_*_lag_histogram, one per side, same save
% locations as their companions above).
%
% OUTPUT (report struct)
%   out_paths  struct with fields runway/ladder (kinematics group map),
%              onset_runway/onset_ladder (onset group map), their
%              all_significant_* counterparts, and lag_histogram_*/
%              onset_lag_histogram_* (the all-significant lag distributions);
%              each a saved figure path or '' if that condition was skipped
%
% Author: Antoine Valera

function report = csp_run_kinematic_group_map(resultsRoot, datasetIds, varargin)
    arguments
        resultsRoot (1,:) char
        datasetIds cell
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct( ...
        'style', csp_figure_style(), 'close', true, 'onset_results_root', ''), ...
        'csp_run_kinematic_group_map', varargin);

    p = csp_paths();
    conditions = {'runway', 'ladder'};
    outPaths = struct('runway', '', 'ladder', '', 'onset_runway', '', 'onset_ladder', '', ...
        'all_significant_runway', '', 'all_significant_ladder', '', ...
        'onset_all_significant_runway', '', 'onset_all_significant_ladder', '', ...
        'lag_histogram_runway', '', 'lag_histogram_ladder', '', ...
        'onset_lag_histogram_runway', '', 'onset_lag_histogram_ladder', '');

    for c = 1:numel(conditions)
        condition = conditions{c};
        conditionDatasetIds = intersect(csp_list_datasets(condition).dataset_id', datasetIds, 'stable');
        if isempty(conditionDatasetIds)
            continue
        end

        kinResults = local_gather_kinematics(resultsRoot, conditionDatasetIds);
        [onsetResults, onsetRunDir] = local_gather_onset( ...
            opts.onset_results_root, p.runsRoot, conditionDatasetIds);
        conditionSubdir = fullfile('condition', condition);

        %% axis-match to Fig. 5D's own resolved range for the same condition, so all
        %% three figures (Fig. 5D, kinematics group map, onset group map) can be
        %% overlaid directly
        fig5 = csp_fig_population_map(onsetResults, opts.style);
        ax5 = findall(fig5, 'Type', 'axes');
        matchXlim = ax5.XLim;
        matchYlim = ax5.YLim;
        close(fig5);

        %% kinematics side: one dot per kinematic target -- this run's own task, so a
        %% plain csp_save_figure already lands it under the currently active
        %% (kinematics) run's own figures/
        fh = csp_fig_kinematic_group_map(kinResults, opts.style, 'xlim', matchXlim, 'ylim', matchYlim);
        outPaths.(condition) = csp_save_figure(fh, 'fig06e_kinematic_group_map', ...
            'subdir', conditionSubdir, 'style', opts.style);
        if opts.close
            close(fh);
        end

        %% onset side: same collapse, one dot per step event instead -- this is the
        %% ONSET run's own figure, so it is saved into onsetRunDir explicitly rather
        %% than wherever this call happens to be executing
        fhOnset = csp_fig_kinematic_group_map(onsetResults, opts.style, 'xlim', matchXlim, 'ylim', matchYlim);
        outPaths.(['onset_', condition]) = local_save_into_run(onsetRunDir, fhOnset, ...
            'fig06e_onset_group_map', conditionSubdir, opts.style);
        if opts.close
            close(fhOnset);
        end

        %% all-significant-pairs supplement, both sides: every significant pair, not just each neuron's best
        fhAllSig = csp_fig_kinematic_group_map_all_significant( ...
            kinResults, opts.style, 'xlim', matchXlim, 'ylim', matchYlim);
        outPaths.(['all_significant_', condition]) = csp_save_figure(fhAllSig, ...
            'fig06e_kinematic_group_map_all_significant', 'subdir', conditionSubdir, 'style', opts.style);
        if opts.close
            close(fhAllSig);
        end

        fhOnsetAllSig = csp_fig_kinematic_group_map_all_significant( ...
            onsetResults, opts.style, 'xlim', matchXlim, 'ylim', matchYlim);
        outPaths.(['onset_all_significant_', condition]) = local_save_into_run(onsetRunDir, fhOnsetAllSig, ...
            'fig06e_onset_group_map_all_significant', conditionSubdir, opts.style);
        if opts.close
            close(fhOnsetAllSig);
        end

        %% all-significant lag-distribution diagnostic: one histogram row per behaviour,
        %% same all-significant pairs the two figures just above pool, viewed as a
        %% distribution instead of a dot per pair
        fhKinHist = csp_fig_group_lag_histogram(kinResults, opts.style, 'mode', 'all_significant');
        outPaths.(['lag_histogram_', condition]) = csp_save_figure(fhKinHist, ...
            'fig06e_kinematic_group_map_all_significant_lag_histogram', ...
            'subdir', conditionSubdir, 'style', opts.style);
        if opts.close
            close(fhKinHist);
        end

        fhOnsetHist = csp_fig_group_lag_histogram(onsetResults, opts.style, 'mode', 'all_significant');
        outPaths.(['onset_lag_histogram_', condition]) = local_save_into_run(onsetRunDir, fhOnsetHist, ...
            'fig06e_onset_group_map_all_significant_lag_histogram', conditionSubdir, opts.style);
        if opts.close
            close(fhOnsetHist);
        end
    end

    report = struct('out_paths', outPaths);
end

%% LOCAL_GATHER_KINEMATICS This run's own unique kinematics PLS results, one per dataset.
function results = local_gather_kinematics(resultsRoot, datasetIds)
    results = cell(1, numel(datasetIds));
    for i = 1:numel(datasetIds)
        matches = dir(fullfile(resultsRoot, 'pls', datasetIds{i}, '*', 'results.mat'));
        if isempty(matches)
            error('csp_run_kinematic_group_map:missingKinematicsResult', ...
                'No kinematics PLS results for %s under %s.', datasetIds{i}, resultsRoot);
        end
        if numel(matches) > 1
            paths = cellfun(@(f, n) fullfile(f, n), {matches.folder}, {matches.name}, ...
                'UniformOutput', false);
            error('csp_run_kinematic_group_map:ambiguousKinematicsResult', ...
                ['Multiple kinematics PLS results for %s under %s. ' ...
                 'Expected exactly one params_id in this run:\n  %s'], ...
                datasetIds{i}, resultsRoot, strjoin(paths, '\n  '));
        end
        results{i} = csp_load_artifact( ...
            fullfile(matches(1).folder, matches(1).name), csp_results_schema('pls'));
    end
end

%% LOCAL_GATHER_ONSET Real ONSET PLS results, either from an explicit onset results_root
%% or uniquely across every run folder, identified by behaviour content (the 4 step events).
%% Also resolves the single run folder every one of these datasets' onset results came
%% from, so the caller can save the onset-side figure back into that SAME run.
function [results, onsetRunDir] = local_gather_onset(onsetResultsRoot, runsRoot, datasetIds)
    onsetEvents = sort({'L stance', 'L swing', 'R stance', 'R swing'});
    results = cell(1, numel(datasetIds));
    runDirs = cell(1, numel(datasetIds));
    for i = 1:numel(datasetIds)
        datasetId = datasetIds{i};
        if ~isempty(onsetResultsRoot)
            matches = dir(fullfile(onsetResultsRoot, 'pls', datasetId, '*', 'results.mat'));
            if isempty(matches)
                error('csp_run_kinematic_group_map:missingOnsetResult', ...
                    'No onset PLS result for %s under onset_results_root %s.', ...
                    datasetId, onsetResultsRoot);
            end
            if numel(matches) > 1
                paths = cellfun(@(f, n) fullfile(f, n), {matches.folder}, {matches.name}, ...
                    'UniformOutput', false);
                error('csp_run_kinematic_group_map:ambiguousOnsetResult', ...
                    ['Multiple onset PLS results for %s under onset_results_root %s. ' ...
                     'Expected exactly one params_id:\n  %s'], ...
                    datasetId, onsetResultsRoot, strjoin(paths, '\n  '));
            end
            candidate = csp_load_artifact(fullfile(matches(1).folder, matches(1).name), ...
                csp_results_schema('pls'));
            local_require_onset(candidate, fullfile(matches(1).folder, matches(1).name), onsetEvents);
            results{i} = candidate;
            % onsetResultsRoot IS a run's own results_root (<run_dir>/data, per
            % csp_begin_run's own convention), so its parent is the run folder.
            runDirs{i} = fileparts(onsetResultsRoot);
            continue
        end

        matches = dir(fullfile(runsRoot, '*', 'data', 'pls', datasetId, '*', 'results.mat'));
        if isempty(matches)
            error('csp_run_kinematic_group_map:missingOnsetResult', ...
                ['No onset PLS result for %s was found under %s. Pass ''onset_results_root'' ' ...
                 'to pin the intended onset batch explicitly.'], datasetId, runsRoot);
        end
        onsetHits = cell(1, 0);
        onsetPaths = cell(1, 0);
        onsetRunDirs = cell(1, 0);
        for m = 1:numel(matches)
            artifactPath = fullfile(matches(m).folder, matches(m).name);
            candidate = csp_load_artifact(artifactPath, csp_results_schema('pls'));
            if isequal(sort(candidate.behaviours), onsetEvents)
                onsetHits{end+1} = candidate; %#ok<AGROW>
                onsetPaths{end+1} = artifactPath; %#ok<AGROW>
                % matches(m).folder is <runsRoot>/<run_id>/data/pls/<datasetId>/<params_id>;
                % strip params_id, datasetId, 'pls', 'data' to land back on <run_id>.
                onsetRunDirs{end+1} = fileparts(fileparts(fileparts(fileparts(matches(m).folder)))); %#ok<AGROW>
            end
        end
        if isempty(onsetHits)
            error('csp_run_kinematic_group_map:noOnsetMatch', ...
                ['Found PLS results for %s under %s, but none matched the onset behaviour set. ' ...
                 'Pass ''onset_results_root'' to pin the intended onset batch explicitly.'], ...
                datasetId, runsRoot);
        end
        if numel(onsetHits) > 1
            error('csp_run_kinematic_group_map:ambiguousOnsetResult', ...
                ['Multiple onset PLS results for %s were found across runs. ' ...
                 'Pass ''onset_results_root'' to pin one explicitly:\n  %s'], ...
                datasetId, strjoin(onsetPaths, '\n  '));
        end
        results{i} = onsetHits{1};
        runDirs{i} = onsetRunDirs{1};
    end
    onsetRunDir = local_unique_run_dir(runDirs);
end

%% LOCAL_UNIQUE_RUN_DIR One shared onset run folder across every requested dataset, or a loud error naming the mismatch.
% The onset-side figures are saved back into "the" onset run, a single folder
% -- if this condition's datasets somehow trace back to different onset runs
% (only possible under auto-discovery, never with an explicit
% onset_results_root), there is no one place to put them, so this refuses to
% guess rather than silently pick one.
function runDir = local_unique_run_dir(runDirs)
    uniqueDirs = unique(runDirs);
    if numel(uniqueDirs) > 1
        error('csp_run_kinematic_group_map:mixedOnsetRuns', ...
            ['The requested datasets'' onset results trace back to more than one run folder:\n  %s\n' ...
             'Pass ''onset_results_root'' to pin a single onset batch explicitly.'], ...
            strjoin(uniqueDirs, '\n  '));
    end
    runDir = uniqueDirs{1};
end

%% LOCAL_REQUIRE_ONSET Fail loudly if an explicit results root does not carry onset PLS outputs.
function local_require_onset(candidate, artifactPath, onsetEvents)
    if ~isequal(sort(candidate.behaviours), onsetEvents)
        error('csp_run_kinematic_group_map:wrongBehaviourSet', ...
            ['%s is not an onset PLS result. Expected behaviours %s, got %s.'], ...
            artifactPath, strjoin(onsetEvents, ', '), strjoin(candidate.behaviours, ', '));
    end
end

%% LOCAL_SAVE_INTO_RUN Save a figure into a SPECIFIC run folder's figures/, not whichever run this call happens to be executing inside.
% csp_save_figure only ever resolves 'figures' to csp_paths()'s currently
% active figures_root -- this whole function normally runs inside the
% KINEMATICS run's own csp_begin_run session, so writing the onset-side
% figure into the (different, already-existing) onset run's figures/ needs a
% temporary CSP_FIGURES_ROOT override, restored immediately after. Same
% technique csp_begin_run itself uses to redirect roots, just scoped to one
% save instead of a whole session.
function outPath = local_save_into_run(runDir, fh, figureId, subdir, style)
    previousRoot = getenv('CSP_FIGURES_ROOT');
    restoreRoot = onCleanup(@() local_restore_figures_root(previousRoot)); %#ok<NASGU>
    setenv('CSP_FIGURES_ROOT', fullfile(runDir, 'figures'));
    clear csp_paths
    outPath = csp_save_figure(fh, figureId, 'subdir', subdir, 'style', style);
end

%% LOCAL_RESTORE_FIGURES_ROOT Undo LOCAL_SAVE_INTO_RUN's temporary CSP_FIGURES_ROOT override.
function local_restore_figures_root(previousRoot)
    setenv('CSP_FIGURES_ROOT', previousRoot);
    clear csp_paths
end
