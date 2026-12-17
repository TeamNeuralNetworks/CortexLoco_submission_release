%% CSP_AUGMENT_REFERENCE_TABLE Write one or more per-neuron model blocks into a re-timestamped copy of the reference table.
%
%   [T, outputPath] = csp_augment_reference_table(entries)
%   [T, outputPath] = csp_augment_reference_table(entries, 'save', false)
%
% ENTRIES is a struct array, one element per analysis block to write this call
% (e.g. PLS2_onset, from one restructured-batch run):
%
%   .prefix    char, e.g. 'PLS2_kin' -- becomes the column-name prefix
%   .records   table, one row per (mouse, recording_id, condition, cluster_id):
%              behavior_labels        cell of 1xB cellstr (redundant per row,
%                                     kept so the array columns are self-indexing)
%              score_by_behavior      cell of 1xB double
%              lag_ms_by_behavior     cell of 1xB double
%              threshold_by_behavior  cell of 1xB double
%              p_by_behavior          cell of 1xB double
%              sig_by_behavior        cell of 1xB logical
%              full_score, full_threshold, full_p, full_sig   optional scalar
%                  columns (event-kernel's whole-model coupling test, which
%                  has no per-behaviour axis)
%   .source_file  char, provenance string for this block (e.g. results_root)
%
% Every score/lag/threshold/p value is written regardless of significance --
% csp_legacy_neuron_spike_counts.m and the rest of this project's tables never
% NaN out a non-significant number. The paired *_sig_by_behavior column is the
% only place significance is asserted, so the underlying values stay
% recoverable. The exported *_best_* columns are significance-aware: when a
% neuron has any significant behaviour, they point to the highest-scoring one
% among those significant behaviours. The unconstrained argmax is preserved in
% the paired *_raw_best_* columns.
%
% VERSIONING
% This is the sole per-neuron reference, but it does NOT accumulate in one
% shared, ever-growing folder. Every csp_run_onset_batch / csp_run_kinematics_batch
% call starts with csp_begin_run, so tables_root is already that run's own
% runs/<run_id>/tables/ by the time this function runs. Each call reads the
% most recent Ref_table_*.mat across EVERY run folder under csp_paths().runsRoot
% (or the frozen bridge source if no run has ever written one), adds/overwrites
% this call's columns, and writes a new Ref_table_<yymmdd_HHmmss>.mat copy into
% THIS run's own tables_root -- so "here's yesterday's run" is one
% self-contained folder that already carries its own reference-table snapshot,
% and deleting a scratch run cleans up its snapshot with it. The source and
% every prior copy in every other run folder are left untouched.
%
% OPTIONS
%   'tables_root'  where THIS call's new copy is written. Defaults to
%                  csp_paths().tablesRoot, which is only correct when the
%                  caller has already redirected it via csp_begin_run -- do
%                  not call this function outside a csp_begin_run session.
%   'source_path'  the frozen reference to fall back to when no run has
%                  written a copy yet (default: <data_root>/bridge/data/Ref_table_260909.mat)
%   'save'         false to compute the augmented table without writing (default true)
%
% Author: Charlotte Bichara

function [T, outputPath] = csp_augment_reference_table(entries, varargin)
    arguments
        entries struct
    end
    arguments (Repeating)
        varargin
    end

    p = csp_paths();
    defaults = struct( ...
        'tables_root', p.tablesRoot, ...
        'source_path', fullfile(p.dataRoot, 'bridge', 'data', 'Ref_table_260909.mat'), ...
        'save', true);
    opts = csp_parse_options(defaults, 'csp_augment_reference_table', varargin);

    %% start from the most recent copy across every run folder, or the frozen source if none exists yet
    [T, previousPath] = local_load_latest(p.runsRoot, opts.source_path);
    T = local_drop_legacy_pls_columns(T);

    %% write every requested block into the same copy
    for e = 1:numel(entries)
        T = local_apply_entry(T, entries(e));
    end

    %% save a new timestamped copy; the source and every prior copy stay untouched
    outputPath = '';
    if opts.save
        if ~isfolder(opts.tables_root); mkdir(opts.tables_root); end
        stamp = char(datetime('now', 'Format', 'yyMMdd_HHmmss'));
        outputPath = fullfile(opts.tables_root, sprintf('Ref_table_%s.mat', stamp));
        No_SS_Cluster_ID_Table = T;
        save(outputPath, 'No_SS_Cluster_ID_Table', '-v7.3');
        fprintf('csp_augment_reference_table: %s -> %s\n', previousPath, outputPath);
    end
end

%% LOCAL_LOAD_LATEST The newest Ref_table_*.mat across every runs/*/tables/ folder, or the frozen source if none exists.
function [T, sourceUsed] = local_load_latest(runsRoot, sourcePath)
    copies = struct([]);
    if isfolder(runsRoot)
        % Every run's own tables/ subfolder, regardless of label (onset and
        % kinematics runs both contribute to the same neuron rows).
        copies = dir(fullfile(runsRoot, '*', 'tables', 'Ref_table_*.mat'));
    end
    if isempty(copies)
        sourceUsed = sourcePath;
    else
        % Names are timestamp-suffixed (yyMMdd_HHmmss), so a plain string sort
        % on the filename is a chronological sort. Run folders are also
        % timestamp-prefixed, so ties within the same second can't straddle
        % two different runs in the wrong order.
        [~, order] = sort({copies.name});
        sourceUsed = fullfile(copies(order(end)).folder, copies(order(end)).name);
        if numel(copies) > 1
            fprintf(['csp_augment_reference_table: %d prior copies found, inheriting newest ' ...
                     '%s\n'], numel(copies), sourceUsed);
        end
    end
    if ~isfile(sourceUsed)
        error('csp_augment_reference_table:missingSource', ...
            'Reference table not found: %s', sourceUsed);
    end
    loaded = load(sourceUsed, 'No_SS_Cluster_ID_Table');
    if ~isfield(loaded, 'No_SS_Cluster_ID_Table') || ~istable(loaded.No_SS_Cluster_ID_Table)
        error('csp_augment_reference_table:badSource', ...
            '%s does not contain the table No_SS_Cluster_ID_Table.', sourceUsed);
    end
    T = loaded.No_SS_Cluster_ID_Table;
end

%% LOCAL_DROP_LEGACY_PLS_COLUMNS Remove obsolete legacy PLS export columns from inherited snapshots.
function T = local_drop_legacy_pls_columns(T)
    legacyPrefix = sprintf('PLS%d_', 1);
    keep = ~startsWith(T.Properties.VariableNames, legacyPrefix);
    T = T(:, keep);
end

%% LOCAL_APPLY_ENTRY Add one analysis block's columns and write its matched rows.
function T = local_apply_entry(T, entry)
    prefix = entry.prefix;
    records = entry.records;
    hasFull = all(ismember({'full_score', 'full_threshold', 'full_p', 'full_sig'}, ...
        records.Properties.VariableNames));

    T = local_ensure_columns(T, prefix, hasFull);
    updatedOn = char(datetime('now'));
    nUpdated = 0;
    nUnmatched = 0;

    for r = 1:height(records)
        mouse = char(records.mouse_id{r});
        condition = char(records.condition{r});
        clusterId = records.cluster_id(r);
        legacyRecording = csp_legacy_recording_number(char(records.recording_id{r}));

        row = find(string(T.Mouse) == string(mouse) & T.Recording == legacyRecording & ...
            strcmpi(string(T.Behavior), csp_legacy_condition_label(condition)) & ...
            T.Cluster_ID == clusterId, 1);
        if isempty(row)
            nUnmatched = nUnmatched + 1;
            continue
        end

        labels = records.behavior_labels{r};
        score = records.score_by_behavior{r};
        lag = records.lag_ms_by_behavior{r};
        threshold = records.threshold_by_behavior{r};
        pValue = records.p_by_behavior{r};
        sig = records.sig_by_behavior{r};

        T.([prefix '_behavior_labels']){row} = labels;
        T.([prefix '_score_by_behavior']){row} = score;
        T.([prefix '_lag_ms_by_behavior']){row} = lag;
        T.([prefix '_threshold_by_behavior']){row} = threshold;
        T.([prefix '_p_by_behavior']){row} = pValue;
        T.([prefix '_sig_by_behavior']){row} = sig;
        T.([prefix '_sig_global'])(row) = any(sig);

        [rawBestIdx, bestIdx] = csp_preferred_behaviour_index(score, sig);
        T.([prefix '_best_behavior'])(row) = bestIdx;
        if isfinite(bestIdx)
            T.([prefix '_best_score'])(row) = score(bestIdx);
            T.([prefix '_best_lag_ms'])(row) = lag(bestIdx);
            T.([prefix '_best_sig'])(row) = sig(bestIdx);
        end
        T.([prefix '_raw_best_behavior'])(row) = rawBestIdx;
        if isfinite(rawBestIdx)
            T.([prefix '_raw_best_score'])(row) = score(rawBestIdx);
            T.([prefix '_raw_best_lag_ms'])(row) = lag(rawBestIdx);
            T.([prefix '_raw_best_sig'])(row) = sig(rawBestIdx);
        end

        if hasFull
            T.([prefix '_full_score'])(row) = records.full_score(r);
            T.([prefix '_full_threshold'])(row) = records.full_threshold(r);
            T.([prefix '_full_p'])(row) = records.full_p(r);
            T.([prefix '_full_sig'])(row) = records.full_sig(r);
        end

        T.([prefix '_source_file']){row} = char(entry.source_file);
        T.([prefix '_updated_on']){row} = updatedOn;
        T.([prefix '_updated'])(row) = true;
        nUpdated = nUpdated + 1;
    end

    if nUnmatched > 0
        warning('csp_augment_reference_table:unmatchedRows', ...
            '%s: %d of %d (mouse, recording, condition, cluster) keys had no matching row.', ...
            prefix, nUnmatched, height(records));
    end
    fprintf('csp_augment_reference_table: %s -- %d updated, %d unmatched\n', ...
        prefix, nUpdated, nUnmatched);
end

%% LOCAL_ENSURE_COLUMNS Add every prefix_* column this block needs, if not already present.
function T = local_ensure_columns(T, prefix, hasFull)
    n = height(T);
    cellNames = {'behavior_labels', 'score_by_behavior', 'lag_ms_by_behavior', ...
        'threshold_by_behavior', 'p_by_behavior', 'sig_by_behavior'};
    for i = 1:numel(cellNames)
        name = [prefix '_' cellNames{i}];
        if ~ismember(name, T.Properties.VariableNames)
            T.(name) = repmat({[]}, n, 1);
        end
    end
    numericNames = {'best_behavior', 'best_score', 'best_lag_ms', ...
        'raw_best_behavior', 'raw_best_score', 'raw_best_lag_ms'};
    for i = 1:numel(numericNames)
        name = [prefix '_' numericNames{i}];
        if ~ismember(name, T.Properties.VariableNames)
            T.(name) = nan(n, 1);
        end
    end
    logicalNames = {'sig_global', 'best_sig', 'raw_best_sig', 'updated'};
    for i = 1:numel(logicalNames)
        name = [prefix '_' logicalNames{i}];
        if ~ismember(name, T.Properties.VariableNames)
            T.(name) = false(n, 1);
        end
    end
    textNames = {'source_file', 'updated_on'};
    for i = 1:numel(textNames)
        name = [prefix '_' textNames{i}];
        if ~ismember(name, T.Properties.VariableNames)
            T.(name) = repmat({''}, n, 1);
        end
    end
    if hasFull
        fullNumeric = {'full_score', 'full_threshold', 'full_p'};
        for i = 1:numel(fullNumeric)
            name = [prefix '_' fullNumeric{i}];
            if ~ismember(name, T.Properties.VariableNames)
                T.(name) = nan(n, 1);
            end
        end
        name = [prefix '_full_sig'];
        if ~ismember(name, T.Properties.VariableNames)
            T.(name) = false(n, 1);
        end
    end
end
