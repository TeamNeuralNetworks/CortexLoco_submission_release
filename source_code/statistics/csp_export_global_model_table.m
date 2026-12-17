%% CSP_EXPORT_GLOBAL_MODEL_TABLE Population/global PLS2 summary, kept separate from the per-neuron reference table.
%
%   [T, outputPath] = csp_export_global_model_table(resultCells, behaviourSet)
%   [T, outputPath] = csp_export_global_model_table(resultCells, 'kinematics', 'save', false)
%
% One row per (dataset, behaviour_set, model_family, lag_model
% [zero_lag/optimal_lag/all_lag]) -- the population-level numbers (zero-lag,
% optimal-lag and all-lag explained variance) that have no per-neuron home,
% and per the publication requirements must not clutter the per-neuron
% reference table. There is no population-level null anywhere in this
% codebase (see csp_pls2_null.m), so these numbers are descriptive EV only --
% no threshold/p/significance columns.
%
% Identity columns carry both this codebase's own naming (dataset_id,
% mouse_id, recording_id, condition) and the reference table's naming (Mouse,
% Recording, Behavior -- the same legacy recNNN ordinal via
% csp_legacy_recording_number), so the two tables line up without a
% translation step ("get the header from the reference table" ).
%
% RESULTCELLS is a cell array of csp_run_pls() results structs, one per
% dataset. BEHAVIOURSET is a free-text tag ('onset', 'kinematics', ...)
% recorded in its own column, matching what the joint-angle batch already
% used to describe itself.
%
% ACCUMULATION
% Same philosophy as csp_augment_reference_table: no shared ever-growing
% file. This call reads every prior runs/*/tables/global_model_summary.tsv,
% keeps every row this call's (dataset_id, behaviour_set) pairs don't touch,
% replaces the rest, and writes the COMBINED result into THIS run's own
% tables_root (already redirected by csp_begin_run) -- so each run's own copy
% is a complete, self-contained cumulative snapshot, not just its own
% contribution, and deleting a run folder never loses history other runs
% still hold.
%
% OPTIONS
%   'tables_root'  where THIS call's combined copy is written. Defaults to
%                  csp_paths().tablesRoot, which is only correct when the
%                  caller has already redirected it via csp_begin_run -- do
%                  not call this function outside a csp_begin_run session.
%   'save'         false to compute without writing (default true)
%
% Author: Antoine Valera

function [T, outputPath] = csp_export_global_model_table(resultCells, behaviourSet, varargin)
    arguments
        resultCells cell
        behaviourSet (1,:) char
    end
    arguments (Repeating)
        varargin
    end

    p = csp_paths();
    opts = csp_parse_options(struct('tables_root', p.tablesRoot, 'save', true), ...
        'csp_export_global_model_table', varargin);

    %% this call's rows
    blocks = cell(numel(resultCells), 1);
    for i = 1:numel(resultCells)
        blocks{i} = local_dataset_rows(resultCells{i}, behaviourSet);
    end
    newRows = vertcat(blocks{:});

    %% merge with every prior run's combined summary, keeping the newest per (dataset_id, behaviour_set)
    [existing, inheritedPath, nInheritedCopies] = local_load_existing(p.runsRoot);
    if ~isempty(existing)
        existing = existing(strcmp(existing.model_family, 'PLS2'), :);
    end
    if isempty(existing)
        T = newRows;
    else
        touched = unique(newRows(:, {'dataset_id', 'behaviour_set'}), 'rows');
        keep = true(height(existing), 1);
        for r = 1:height(touched)
            keep = keep & ~(strcmp(existing.dataset_id, touched.dataset_id{r}) & ...
                strcmp(existing.behaviour_set, touched.behaviour_set{r}));
        end
        T = [existing(keep, :); newRows];
    end
    T = sortrows(T, {'behaviour_set', 'dataset_id', 'model_family', 'lag_model'});

    outputPath = fullfile(char(opts.tables_root), 'global_model_summary.tsv');
    if opts.save
        if ~isfolder(opts.tables_root); mkdir(char(opts.tables_root)); end
        writetable(T, outputPath, 'FileType', 'text', 'Delimiter', '\t');
        if isempty(inheritedPath)
            fprintf('csp_export_global_model_table: fresh start -> %s (%d rows)\n', ...
                outputPath, height(T));
        else
            fprintf(['csp_export_global_model_table: inherited newest prior snapshot ' ...
                     '(%d copy/copies scanned) %s -> %s (%d rows)\n'], ...
                nInheritedCopies, inheritedPath, outputPath, height(T));
        end
    end
end

%% LOCAL_LOAD_EXISTING The newest global_model_summary.tsv across every runs/*/tables/ folder, or empty if none exists.
function [T, latestPath, nCopies] = local_load_existing(runsRoot)
    T = [];
    latestPath = '';
    nCopies = 0;
    copies = struct([]);
    if isfolder(runsRoot)
        copies = dir(fullfile(runsRoot, '*', 'tables', 'global_model_summary.tsv'));
    end
    if isempty(copies)
        return
    end
    nCopies = numel(copies);
    [~, order] = sort({copies.name});
    latestPath = fullfile(copies(order(end)).folder, copies(order(end)).name);

    % readtable's plain type auto-detection reads mouse_id ('0023') as the
    % NUMBER 23, silently dropping the leading zero -- and separately infers
    % 'string' for the rest where newRows uses 'cell', which vertcat then
    % refuses to concatenate. Force every identity/text column's type
    % explicitly instead of trusting content-based detection.
    importOpts = detectImportOptions(latestPath, 'FileType', 'text', 'Delimiter', '\t');
    textColumns = {'behaviour_set', 'dataset_id', 'mouse_id', 'recording_id', ...
        'condition', 'Mouse', 'Behavior', 'model_family', 'lag_model', ...
        'best_behaviour', 'ev_by_behaviour_percent'};
    importOpts = setvartype(importOpts, ...
        intersect(textColumns, importOpts.VariableNames, 'stable'), 'char');
    T = readtable(latestPath, importOpts);
end

%% LOCAL_DATASET_ROWS Three rows (zero/optimal/all-lag) for one dataset's canonical PLS2 result.
function T = local_dataset_rows(results, behaviourSet)
    models = {'zero_lag'; 'optimal_lag'; 'all_lag'};
    modelFamily = repmat({'PLS2'}, 3, 1);
    values = {results.population.zero_lag_ev; ...
              results.population.optimal_lag_ev; ...
              results.population.all_lag_ev};

    nModels = numel(models);
    meanEvPercent = nan(nModels, 1);
    bestBehaviour = cell(nModels, 1);
    bestBehaviourEvPercent = nan(nModels, 1);
    evByBehaviourPercent = cell(nModels, 1);
    for i = 1:nModels
        ev = values{i};
        meanEvPercent(i) = 100 * mean(ev, 'omitnan');
        [bestEv, bestIdx] = max(ev, [], 'omitnan');
        if ~isempty(bestIdx) && isfinite(bestEv)
            bestBehaviour{i} = results.behaviours{bestIdx};
            bestBehaviourEvPercent(i) = 100 * bestEv;
        else
            bestBehaviour{i} = '';
        end
        evByBehaviourPercent{i} = mat2str(100 * ev, 6);
    end

    legacyRecording = repmat(csp_legacy_recording_number(results.recording_id), nModels, 1);
    T = table( ...
        repmat({behaviourSet}, nModels, 1), ...
        repmat({results.dataset_id}, nModels, 1), ...
        repmat({results.mouse_id}, nModels, 1), ...
        repmat({results.recording_id}, nModels, 1), ...
        repmat({results.condition}, nModels, 1), ...
        repmat({results.mouse_id}, nModels, 1), legacyRecording, ...
        repmat({results.condition}, nModels, 1), ...
        modelFamily, models, meanEvPercent, bestBehaviour, bestBehaviourEvPercent, evByBehaviourPercent, ...
        'VariableNames', {'behaviour_set', 'dataset_id', 'mouse_id', 'recording_id', 'condition', ...
        'Mouse', 'Recording', 'Behavior', ...
        'model_family', 'lag_model', 'mean_ev_percent', 'best_behaviour', ...
        'best_behaviour_ev_percent', 'ev_by_behaviour_percent'});
end
