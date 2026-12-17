%% CSP_FIG5D_ONSET_VS_PSTH_OVERLAP (formerly script46_plsonset_vs_psth_overlap_table.m) -- Overlap table between PLS-onset+ and event-locked (PSTH+) neurons
%
% OUTPUTS (figures/)
%   fig5d_overlap_plsonset_vs_psth_overlap.tsv   one row per task (durable)
%
% Author: Matilde Cordero-Erausquin

%% setup
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
onsetT = readtable(fullfile(figDir, 'fig6g_encoding_category_by_csn.tsv'), 'FileType', 'text', 'Delimiter', '\t');
psthT = readtable(fullfile(figDir, 'fig5d_psth_category_psth_locked_by_category.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% join the two per-neuron tables
[found, loc] = ismember(strcat(onsetT.dataset_id, '#', string(onsetT.cluster_id)), ...
    strcat(psthT.dataset_id, '#', string(psthT.cluster_id)));
if ~all(found)
    error('csp_fig5d_onset_vs_psth_overlap:joinFailed', '%d neurons have no PSTH record.', nnz(~found));
end
plsOnset = logical(onsetT.onset_sig);
psth = logical(psthT.psth_sig(loc));

%% count the overlap per task and pooled
conditions = {'runway', 'ladder', 'all'};
records = {};
for c = 1:numel(conditions)
    if strcmp(conditions{c}, 'all')
        inCond = true(height(onsetT), 1);
    else
        inCond = strcmp(onsetT.condition, conditions{c});
    end
    both = nnz(inCond & plsOnset & psth);
    onsetOnly = nnz(inCond & plsOnset & ~psth);
    psthOnly = nnz(inCond & ~plsOnset & psth);
    neither = nnz(inCond & ~plsOnset & ~psth);
    [~, pFisher, st] = fishertest([both onsetOnly; psthOnly neither]);
    records(end+1, :) = {conditions{c}, both + onsetOnly + psthOnly + neither, both + onsetOnly, both + psthOnly, ...
        both, onsetOnly, psthOnly, neither, 100 * both / (both + onsetOnly), 100 * both / (both + psthOnly), ...
        st.OddsRatio, pFisher}; %#ok<AGROW>
end
resultT = cell2table(records, 'VariableNames', {'condition', 'N', 'PLSonset_n', 'PSTH_n', 'both', 'PLSonset_only', ...
    'PSTH_only', 'neither', 'pct_PSTH_among_PLSonset', 'pct_PLSonset_among_PSTH', 'odds_ratio', 'p_fisher'});
disp(resultT);
writetable(resultT, fullfile(figDir, 'fig5d_overlap_plsonset_vs_psth_overlap.tsv'), 'FileType', 'text', 'Delimiter', '\t');
