%% CSP_COMPARE_DATASETS Line the same neurons up across datasets.
%
%   comparison = csp_compare_datasets({runwayResults, ladderResults})
%   [comparison, T] = csp_compare_datasets(R, 'alpha', 0.05)
%
% Two datasets from the SAME recording -- the same animal walking on the runway
% and on the ladder -- contain the same sorted clusters. This matches them by
% cluster_id and asks whether each neuron's answer survived the change of task:
% does its preferred lag land in the same place, and do the two runs agree about
% which neurons are significant at all.
%
% MATCHING IS BY cluster_id AND ONLY WITHIN ONE recording_id. Cluster ids are
% assigned per sort, so cluster 53 in one animal has nothing to do with cluster
% 53 in another; matching across animals would silently pair unrelated cells.
% Datasets from different recordings are still summarised, but only as separate
% populations -- there is no per-neuron pairing between them.
%
% WHAT AGREEMENT MEANS. A neuron whose lag is the same in both tasks is
% evidence the lag is a property of the neuron. Wide disagreement is not
% automatically a negative result: lag is estimated per dataset from a different
% number of strides, and a neuron that is not significant in either run has no
% lag to compare in the first place. Read `paired_significant` before reading
% `lag_difference_ms`.
%
% INPUT
%   resultsList  cell array of current-schema PLS results structs, or a
%                cellstr of dataset_ids to load stored results for
%
% OPTIONS
%   'alpha'      significance threshold (default 0.05)
%   'correction' 'fwer' (default) uses the max-statistic p, which controls the
%                error rate over every neuron x behaviour x lag at once and is
%                severe on the small populations here; 'raw' uses the
%                uncorrected p, which is the honest thing to LOOK at when fwer
%                admits nobody, and the dishonest thing to report as a result.
%   'params_id'  which stored run to load when given dataset_ids
%
% OUTPUT
%   comparison  .pairs       one struct per matched (recording, behaviour) with
%                            lag_a/lag_b, ev_a/ev_b, significance and the
%                            agreement summary
%               .datasets    one row per dataset: neurons, significant count
%               .recordings  which recordings had two or more datasets
%   longTable   one row per (recording, cluster, behaviour, dataset pair)
%
% The simple counterpart of the cleanup branch's export_lag_summary.m, which
% flattened every animal and condition into one spreadsheet. That table is now
% csp_pls_long_table; what it could not do, and this does, is pair a neuron with
% itself across two runs.
%
% Author: Charlotte Bichara, Antoine Valera

function [comparison, longTable] = csp_compare_datasets(resultsList, varargin)
    opts = csp_parse_options( ...
        struct('alpha', 0.05, 'correction', 'fwer', 'params_id', ''), ...
        'csp_compare_datasets', varargin);
    opts.correction = lower(char(opts.correction));
    if ~ismember(opts.correction, {'fwer', 'raw'})
        error('csp_compare_datasets:badCorrection', ...
            '''correction'' must be ''fwer'' or ''raw'', got ''%s''.', opts.correction);
    end

    R = local_load(resultsList, opts);
    if numel(R) < 2
        error('csp_compare_datasets:tooFew', ...
            'Need at least two datasets to compare; got %d.', numel(R));
    end

    %% per-dataset summary
    datasetRows = cell(numel(R), 1);
    for i = 1:numel(R)
        sig = local_significant(R{i}, opts);
        datasetRows{i} = table(string(R{i}.dataset_id), string(R{i}.recording_id), ...
            string(R{i}.condition), numel(R{i}.cluster_ids), ...
            nnz(any(sig, 2)), R{i}.null.computed, ...
            'VariableNames', {'Dataset', 'Recording', 'Condition', ...
                              'Neurons', 'SignificantNeurons', 'HasNull'});
    end
    comparison = struct();
    comparison.datasets = vertcat(datasetRows{:});
    comparison.alpha = opts.alpha;
    comparison.correction = opts.correction;

    %% pair up datasets that share a recording
    recordingIds = cellfun(@(r) string(r.recording_id), R);
    [uniqueRecordings, ~, groupOf] = unique(recordingIds, 'stable');

    pairs = struct('recording_id', {}, 'dataset_a', {}, 'dataset_b', {}, ...
        'behaviour', {}, 'cluster_ids', {}, 'lag_a_ms', {}, 'lag_b_ms', {}, ...
        'ev_a', {}, 'ev_b', {}, 'sig_a', {}, 'sig_b', {}, ...
        'lag_difference_ms', {}, 'lag_correlation', {}, ...
        'median_abs_lag_difference_ms', {}, 'n_paired_significant', {});
    rows = {};

    for g = 1:numel(uniqueRecordings)
        members = find(groupOf == g);
        if numel(members) < 2
            continue
        end
        for ii = 1:numel(members) - 1
            for jj = ii + 1:numel(members)
                A = R{members(ii)};
                B = R{members(jj)};
                [newPairs, newRows] = local_pair(A, B, opts);
                pairs = [pairs, newPairs]; %#ok<AGROW>
                rows = [rows; newRows];    %#ok<AGROW>
            end
        end
    end

    comparison.pairs = pairs;
    comparison.recordings = uniqueRecordings(:);
    comparison.n_pairable = numel(pairs);

    if isempty(rows)
        longTable = local_empty_table();
    else
        longTable = vertcat(rows{:});
    end

    local_report(comparison);
end

%% LOCAL_LOAD Accept results structs directly, or load them by dataset_id.
function R = local_load(resultsList, opts)
    if isstruct(resultsList)
        R = {resultsList};
        return
    end
    R = resultsList(:)';
    for i = 1:numel(R)
        if ~ischar(R{i}) && ~isstring(R{i})
            continue
        end
        p = csp_paths();
        datasetId = char(R{i});
        analysisDir = fullfile(p.resultsRoot, 'pls', datasetId);
        paramsId = opts.params_id;
        if isempty(paramsId)
            entries = dir(fullfile(analysisDir, 'pls_*'));
            entries = entries([entries.isdir]);
            if numel(entries) ~= 1
                error('csp_compare_datasets:ambiguousRun', ...
                    ['%s has %d stored PLS runs; pass ''params_id'' to say which, ' ...
                     'or pass results structs directly.'], datasetId, numel(entries));
            end
            paramsId = entries(1).name;
        end
        R{i} = csp_load_artifact(fullfile(analysisDir, paramsId, 'results.mat'), ...
            csp_results_schema('pls'));
    end
end

%% LOCAL_SIGNIFICANT N x B logical, all false when no null was computed.
function sig = local_significant(results, opts)
    if ~isfield(results, 'null') || ~results.null.computed
        sig = false(size(results.best_ev));
        return
    end
    if strcmp(opts.correction, 'raw')
        sig = results.null.p_value_raw < opts.alpha;
    else
        sig = results.null.p_value_fwer < opts.alpha;
    end
end

%% LOCAL_PAIR Match two datasets' shared clusters and behaviours, and compare them.
function [pairs, rows] = local_pair(A, B, opts)
    pairs = struct('recording_id', {}, 'dataset_a', {}, 'dataset_b', {}, ...
        'behaviour', {}, 'cluster_ids', {}, 'lag_a_ms', {}, 'lag_b_ms', {}, ...
        'ev_a', {}, 'ev_b', {}, 'sig_a', {}, 'sig_b', {}, ...
        'lag_difference_ms', {}, 'lag_correlation', {}, ...
        'median_abs_lag_difference_ms', {}, 'n_paired_significant', {});
    rows = {};

    [clusters, iA, iB] = intersect(A.cluster_ids(:), B.cluster_ids(:), 'stable');
    if isempty(clusters)
        warning('csp_compare_datasets:noSharedClusters', ...
            '%s and %s share a recording but no cluster_id.', ...
            A.dataset_id, B.dataset_id);
        return
    end

    behaviours = intersect(A.behaviours, B.behaviours, 'stable');
    sigA = local_significant(A, opts);
    sigB = local_significant(B, opts);

    for k = 1:numel(behaviours)
        bA = find(strcmp(A.behaviours, behaviours{k}), 1);
        bB = find(strcmp(B.behaviours, behaviours{k}), 1);

        lagA = A.best_lag_ms(iA, bA);
        lagB = B.best_lag_ms(iB, bB);
        evA  = A.best_ev(iA, bA);
        evB  = B.best_ev(iB, bB);
        sA   = sigA(iA, bA);
        sB   = sigB(iB, bB);

        % Lag agreement is only meaningful where both runs found something. A lag
        % read off a non-significant scan is the argmax of noise.
        both = sA & sB;
        if nnz(both) >= 3
            lagCorr = corr(lagA(both), lagB(both), 'rows', 'complete');
        else
            lagCorr = NaN;
        end

        p = struct( ...
            'recording_id', A.recording_id, ...
            'dataset_a', A.dataset_id, 'dataset_b', B.dataset_id, ...
            'behaviour', behaviours{k}, 'cluster_ids', clusters, ...
            'lag_a_ms', lagA, 'lag_b_ms', lagB, 'ev_a', evA, 'ev_b', evB, ...
            'sig_a', sA, 'sig_b', sB, ...
            'lag_difference_ms', lagB - lagA, ...
            'lag_correlation', lagCorr, ...
            'median_abs_lag_difference_ms', median(abs(lagB(both) - lagA(both)), 'omitnan'), ...
            'n_paired_significant', nnz(both));
        pairs(end+1) = p; %#ok<AGROW>

        rows{end+1} = table( ...
            repmat(string(A.recording_id), numel(clusters), 1), ...
            repmat(string(A.dataset_id), numel(clusters), 1), ...
            repmat(string(B.dataset_id), numel(clusters), 1), ...
            clusters, repmat(string(behaviours{k}), numel(clusters), 1), ...
            lagA, lagB, lagB - lagA, evA, evB, sA, sB, sA & sB, ...
            'VariableNames', {'Recording', 'DatasetA', 'DatasetB', 'ClusterID', ...
                'Behaviour', 'LagA_ms', 'LagB_ms', 'LagDiff_ms', 'EV_A', 'EV_B', ...
                'SigA', 'SigB', 'SigBoth'}); %#ok<AGROW>
    end
end

%% LOCAL_EMPTY_TABLE A 0-row table of the long-table schema, when no pair exists.
function T = local_empty_table()
    names = {'Recording', 'DatasetA', 'DatasetB', 'ClusterID', 'Behaviour', ...
        'LagA_ms', 'LagB_ms', 'LagDiff_ms', 'EV_A', 'EV_B', 'SigA', 'SigB', 'SigBoth'};
    T = cell2table(cell(0, numel(names)), 'VariableNames', names);
end

%% LOCAL_REPORT Print a one-line-per-pair summary of the comparison.
function local_report(comparison)
    fprintf(['csp_compare_datasets: %d dataset(s), %d pairable comparison(s), ' ...
        '%s p < %.3g\n'], height(comparison.datasets), comparison.n_pairable, ...
        comparison.correction, comparison.alpha);
    if comparison.n_pairable == 0
        fprintf(['  No two datasets share a recording_id, so no neuron can be ' ...
            'paired.\n  Compare the same animal across conditions, e.g. ' ...
            'm0031_s02_runway and m0031_s02_ladder.\n']);
        return
    end
    for i = 1:numel(comparison.pairs)
        p = comparison.pairs(i);
        fprintf(['  %-9s %s vs %s: %d/%d neurons significant in both, ' ...
            'lag r=%.2f, median |dlag|=%.0f ms\n'], ...
            p.behaviour, p.dataset_a, p.dataset_b, p.n_paired_significant, ...
            numel(p.cluster_ids), p.lag_correlation, ...
            p.median_abs_lag_difference_ms);
    end
end
