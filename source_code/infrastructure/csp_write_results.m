%% CSP_WRITE_RESULTS Persist an analysis result in both required forms.
%
%   outDir = csp_write_results('pls', results, longTable)
%
% Writes
%   <results_root>/<analysisType>/<dataset_id>/<params_id>/results.mat
%   <results_root>/<analysisType>/<dataset_id>/<params_id>/results_long.tsv
%
% results must carry .schema, .dataset_id and .provenance; csp_save_artifact
% enforces the rest.
%
% WHY TWO FORMS
% results.mat is the nested struct an analysis naturally produces. It is
% authoritative but awkward to query. results_long.tsv is the tidy interchange
% layer: one row per (neuron x behaviour x lag) or whatever the analysis's unit
% of inference is. Group figures, summary tables and stats read the tidy table,
% which is why group analysis stops needing its own pipeline -- it becomes a
% groupsummary over concatenated tables.
%
% The tidy table is also what replaces mutating a shared cluster table in place.
% An analysis writing into a file that other analyses also read makes results
% order-dependent and untraceable.
%
% Author: Charlotte Bichara, Antoine Valera

function outDir = csp_write_results(analysisType, results, longTable)
    arguments
        analysisType (1,:) char
        results struct
        longTable table
    end

    %% require the fields csp_save_artifact and the output path both need
    required = {'dataset_id', 'provenance'};
    missing = required(~isfield(results, required));
    if ~isempty(missing)
        error('csp_write_results:missingFields', ...
            'results is missing required field(s): %s', strjoin(missing, ', '));
    end

    paramsId = results.provenance.params_id;
    if isempty(paramsId)
        error('csp_write_results:noParamsId', ...
            ['results.provenance.params_id is empty. Analyses must stamp their ' ...
             'parameters, otherwise two runs with different settings collide.']);
    end

    %% build the output directory from dataset_id and params_id
    p = csp_paths();
    outDir = fullfile(p.resultsRoot, analysisType, results.dataset_id, paramsId);
    if ~isfolder(outDir)
        mkdir(outDir);
    end

    %% write the authoritative struct, then the tidy interchange table
    csp_save_artifact(fullfile(outDir, 'results.mat'), results);

    longPath = fullfile(outDir, 'results_long.tsv');
    writetable(longTable, longPath, 'FileType', 'text', 'Delimiter', '\t');

    fprintf('csp_write_results: wrote %s (%d long rows)\n', outDir, height(longTable));
end
