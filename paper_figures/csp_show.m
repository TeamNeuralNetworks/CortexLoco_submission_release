%% CSP_SHOW Draw the manifest figures for a results struct already in hand.
%
%   csp_show(results)                              % every figure for that analysis
%   csp_show(results, 'only', 'fig03a_psth_neuron_traces')
%   csp_show({resA, resB, resC})                   % the group figures instead
%   figs = csp_show(results, 'save', true)
%
% The in-memory sibling of csp_make_all_figures. That one addresses figures by
% dataset_id and loads the artifact from disk; this one takes the struct you
% already have, whether it came from a fresh csp_run_* or from
% csp_load_artifact. Both consult the same manifest, so neither can draw a panel
% the other does not know about.
%
% WHICH FIGURES. The analysis is read from results.schema, and the manifest rows
% for that analysis decide the rest. Nothing here holds a list of figure names --
% adding a manifest row is the only way to add a panel, which is the property
% that makes the manifest a contract rather than documentation.
%
% A single results struct draws the per_dataset rows. A cell array of them draws
% the group rows, which is what those rows expect: they pool datasets.
%
% THIS DOES NOT COMPUTE. It is the reason csp_run_* can take 'render' without
% blurring the compute/figure boundary: the analysis calls this, this calls the
% csp_fig_* functions, and every one of them works just as well on an artifact
% loaded from disk months later. Nothing a figure shows depends on having just
% run the fit.
%
% OPTIONS
%   'only'    figure_id or cellstr of them; default every row for the analysis
%   'style'   csp_figure_style struct
%   'save'    also write each figure to the figures tree (default false)
%   'close'   close each figure after saving; only meaningful with 'save'
%
% Author: Charlotte Bichara, Antoine Valera

function figHandles = csp_show(results, varargin)
    opts = csp_parse_options( ...
        struct('only', {{}}, 'style', csp_figure_style(), ...
               'save', false, 'close', false), ...
        'csp_show', varargin);
    if ischar(opts.only) || isstring(opts.only)
        opts.only = cellstr(opts.only);
    end

    isGroup = iscell(results);
    first = results;
    if isGroup
        if isempty(results)
            error('csp_show:emptyGroup', 'csp_show was given an empty cell array.');
        end
        first = results{1};
    end

    analysis = local_analysis_of(first);
    entries = local_entries(analysis, results, isGroup, opts.only);
    outputSubdir = local_subdir(results, isGroup);

    %% draw (and optionally save) every matching manifest row
    figHandles = gobjects(1, numel(entries));
    for i = 1:numel(entries)
        figHandles(i) = entries(i).draw_fn(results, opts.style);
        if opts.save
            csp_save_figure(figHandles(i), entries(i).figure_id, ...
                'subdir', local_entry_subdir(entries(i), results, isGroup), 'style', opts.style);
            if opts.close
                close(figHandles(i));
            end
        end
    end

    fprintf('csp_show: %d %s figure(s) for %s\n', numel(entries), analysis, ...
        outputSubdir);
end

%% LOCAL_ANALYSIS_OF Read the analysis name out of the schema, not out of a guess.
function analysis = local_analysis_of(results)
    if ~isstruct(results)
        error('csp_show:notResults', ...
            ['csp_show takes a results struct from csp_run_pls / csp_run_psth / ' ...
             'csp_run_event_kernel, or a cell array of them -- not a %s.'], class(results));
    end
    if ~isfield(results, 'schema')
        error('csp_show:notResults', ...
            ['This struct has no schema field, so it did not come from a csp_run_* ' ...
             'function. Fields present: %s.'], strjoin(fieldnames(results)', ', '));
    end
    token = regexp(char(results.schema), '^csp\.results\.(\w+)/', 'tokens', 'once');
    if isempty(token)
        error('csp_show:badSchema', ...
            '''%s'' is not a results schema.', char(results.schema));
    end
    analysis = token{1};
    % Fail here rather than drawing with a stale reader: csp_results_schema is the
    % single declaration of what the current code writes.
    expected = csp_results_schema(analysis);
    if ~strcmp(results.schema, expected)
        error('csp_show:staleSchema', ...
            ['These results declare ''%s'' but the current code writes ''%s''. ' ...
             'Re-run the analysis before drawing.'], results.schema, expected);
    end
end

%% LOCAL_ENTRIES The manifest rows matching this analysis, scope, and (if given) figure_id filter.
function entries = local_entries(analysis, results, isGroup, only)
    M = csp_paper_manifest();
    if isGroup
        wantedScope = 'group';
    else
        wantedScope = 'per_dataset';
    end
    keep = strcmp({M.analysis}, analysis) & strcmp({M.scope}, wantedScope);

    % The manifest intentionally gives condition-level group rows the same
    % export stem as their per-dataset counterpart. Select the row matching
    % the supplied condition, so csp_show({runwayResults}) cannot also draw
    % the ladder row and overwrite the same file.
    if isGroup
        conditions = local_group_conditions(results);
        for i = find(keep)
            keep(i) = local_group_row_matches(M(i), conditions);
        end
    end

    if ~isempty(only)
        unknown = setdiff(only, {M.figure_id});
        if ~isempty(unknown)
            error('csp_show:unknownFigure', ...
                'No manifest row named %s. Rows for %s: %s.', ...
                strjoin(unknown, ', '), analysis, strjoin({M(keep).figure_id}, ', '));
        end
        keep = keep & ismember({M.figure_id}, only);
    end

    entries = M(keep);
    if isempty(entries)
        error('csp_show:noFigures', ...
            'The manifest has no %s row for the %s analysis.', wantedScope, analysis);
    end
end

%% LOCAL_ENTRY_SUBDIR Honour a manifest row's explicit condition export folder.
function name = local_entry_subdir(entry, results, isGroup)
    if isGroup && isfield(entry, 'output_condition') && ~isempty(entry.output_condition)
        name = fullfile('condition', char(entry.output_condition));
    else
        name = local_subdir(results, isGroup);
    end
end

%% LOCAL_GROUP_ROW_MATCHES Select condition-specific rows, or all-condition rows.
function tf = local_group_row_matches(entry, conditions)
    spec = entry.datasets;
    if iscell(spec)
        tf = false;
        return
    end
    token = lower(char(spec));
    if numel(conditions) == 1
        tf = strcmp(token, conditions{1});
    else
        tf = strcmp(token, 'all');
    end
end

%% LOCAL_GROUP_CONDITIONS Return the unique gait conditions represented in a group cell array.
function conditions = local_group_conditions(results)
    if ~all(cellfun(@(r) isfield(r, 'condition') && ~isempty(r.condition), results))
        error('csp_show:missingCondition', ...
            'Group figures require every Results struct to declare a condition.');
    end
    conditions = unique(cellfun(@(r) lower(char(r.condition)), results, ...
        'UniformOutput', false), 'stable');
end

%% LOCAL_SUBDIR The figures-tree subfolder: the dataset_id, condition, or all-condition group.
function name = local_subdir(results, isGroup)
    if isGroup
        conditions = local_group_conditions(results);
        if numel(conditions) == 1
            name = fullfile('condition', conditions{1});
        else
            name = fullfile('group', 'all_conditions');
        end
    else
        name = results.dataset_id;
    end
end
