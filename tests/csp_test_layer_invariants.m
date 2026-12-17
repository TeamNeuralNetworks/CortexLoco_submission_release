%% CSP_TEST_LAYER_INVARIANTS Enforce the boundaries the restructure exists to create.
%
%   report = csp_test_layer_invariants()
%
% The whole point of the redesign is that compute and drawing are separated by a
% persisted artifact. That separation is only real if it is checked, so these
% rules are greppable and tested rather than merely documented.
%
% RULES
%   1. No figure calls under analysis_*/, dataset_preparation/ or
%      source_data_ingestion/. Analyses return Results; drawing lives in
%      figure_generation/ and paper_figures/.
%   2. source_data_ingestion/ may read raw files but must never write. Every
%      other layer goes through csp_save_artifact / csp_load_artifact, so
%      provenance cannot be skipped.
%   3. Only source_data_ingestion/ may reference the source roots. Everything
%      downstream addresses data by dataset_id.
%   4. figure_generation/ and paper_figures/ must not build datasets or run
%      analyses. Figures read artifacts; they never recompute.
%   5. An analysis may draw its own figures, but only by passing the finished
%      results to csp_show. Reaching for a csp_fig_* function directly would put
%      drawing code back inside compute, which rule 1 exists to prevent.
%
% Author: Charlotte Bichara, Antoine Valera

function report = csp_test_layer_invariants()
    p = csp_paths();
    src = p.sourceCodeRoot;

    checks = {};

    computeDirs = {'analysis_pls', 'analysis_psth', 'analysis_phase', 'analysis_opto', 'statistics', ...
                   'dataset_preparation', 'source_data_ingestion'};
    checks{end+1} = local_rule('no figures in compute layers', computeDirs, ...
        '(^|[^\w.])(figure|subplot|nexttile|tiledlayout|plot|imagesc|exportgraphics)\s*\(', ...
        src, {});

    % Ingestion is the one layer allowed to read raw files -- that is its job -- but
    % it must never write. Everything else goes through the artifact functions so
    % provenance cannot be skipped.
    checks{end+1} = local_rule('ingestion never writes', {'source_data_ingestion'}, ...
        '(^|[^\w.])save\s*\(', src, {});

    checks{end+1} = local_rule('no bare load/save outside infrastructure', ...
        {'analysis_pls', 'analysis_psth', 'analysis_phase', 'analysis_opto', 'statistics', ...
         'dataset_preparation', 'recording_registry', 'figure_generation'}, ...
        '(^|[^\w.])(load|save)\s*\(', src, ...
        {'csp_load_artifact', 'csp_save_artifact', 'csp_write_results'});

    checks{end+1} = local_rule('only ingestion touches source roots', ...
        {'analysis_pls', 'analysis_psth', 'analysis_phase', 'analysis_opto', 'statistics', 'figure_generation'}, ...
        '(sourceRoot|recordingsRoot)', src, {});

    checks{end+1} = local_rule('figures never compute', {'figure_generation'}, ...
        '(csp_build_dataset|csp_run_pls|csp_run_psth|csp_run_phase_dtw)\s*\(', src, {});

    % csp_run_* may draw, but only by handing the finished results to csp_show. That
    % keeps the drawing code itself out of the compute layer and keeps every figure
    % reachable from a stored artifact: csp_show works the same on a struct loaded
    % from disk months later. Calling a csp_fig_* function directly from an analysis
    % would be the version that ties a panel to a live fit.
    %
    % dataset_preparation/ is deliberately not covered. csp_behaviour('render', true)
    % plots the channels it just loaded, which is a preview of raw data, not a panel
    % derived from a Results artifact -- there is no artifact to redraw it from and
    % no manifest row that could name it.
    analysisDirs = {'analysis_pls', 'analysis_psth', 'analysis_phase', 'analysis_opto', 'statistics'};
    checks{end+1} = local_rule('analyses draw only via csp_show', analysisDirs, ...
        '(csp_fig_\w+|csp_plot_\w+|csp_save_figure|csp_new_figure)\s*\(', src, {});

    report = vertcat(checks{:});
    report = struct2table(report);

    fprintf('\n=== csp_test_layer_invariants ===\n');
    disp(report(:, {'rule', 'n_violations', 'status'}));

    violations = report(report.n_violations > 0, :);
    if isempty(violations)
        fprintf('PASS: all layer invariants hold.\n');
    else
        fprintf(2, 'FAIL: %d rule(s) violated.\n', height(violations));
        for i = 1:height(violations)
            fprintf(2, '\n  %s:\n', violations.rule{i});
            details = violations.details{i};
            for j = 1:numel(details)
                fprintf(2, '    %s\n', details{j});
            end
        end
    end
end

%% LOCAL_RULE Grep one pattern across a set of layer folders.
function row = local_rule(ruleName, folders, pattern, srcRoot, allowedTokens)
    details = {};
    for f = 1:numel(folders)
        folder = fullfile(srcRoot, folders{f});
        if ~isfolder(folder); continue; end
        files = dir(fullfile(folder, '*.m'));
        for k = 1:numel(files)
            filePath = fullfile(files(k).folder, files(k).name);
            hits = local_scan(filePath, pattern, allowedTokens);
            for h = 1:numel(hits)
                details{end+1} = sprintf('%s/%s:%d  %s', ...
                    folders{f}, files(k).name, hits(h).line, hits(h).text); %#ok<AGROW>
            end
        end
    end

    row = struct('rule', ruleName, 'n_violations', numel(details), ...
        'status', local_status(numel(details)), 'details', {details});
end

%% LOCAL_SCAN Matching non-comment lines, minus explicitly allowed tokens.
function hits = local_scan(filePath, pattern, allowedTokens)
    hits = struct('line', {}, 'text', {});
    lines = regexp(fileread(filePath), '\r\n|\n|\r', 'split');
    for i = 1:numel(lines)
        raw = lines{i};
        trimmed = strtrim(raw);
        if isempty(trimmed) || startsWith(trimmed, '%')
            continue
        end
        code = local_strip_trailing_comment(raw);
        if isempty(regexp(code, pattern, 'once'))
            continue
        end
        if ~isempty(allowedTokens) && any(contains(code, allowedTokens))
            continue
        end
        hits(end+1) = struct('line', i, 'text', strtrim(code)); %#ok<AGROW>
    end
end

%% LOCAL_STRIP_TRAILING_COMMENT Drop a trailing % comment, respecting quotes.
function code = local_strip_trailing_comment(raw)
    inString = false;
    for i = 1:numel(raw)
        c = raw(i);
        if c == ''''
            inString = ~inString;
        elseif c == '%' && ~inString
            code = raw(1:i-1);
            return
        end
    end
    code = raw;
end

%% LOCAL_STATUS 'PASS' when n is 0, 'FAIL' otherwise.
function s = local_status(n)
    if n == 0
        s = 'PASS';
    else
        s = 'FAIL';
    end
end
