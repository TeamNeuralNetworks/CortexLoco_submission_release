%% CSP_TEXT_PHASE_EVENT_PER_ANIMAL (formerly script48_phase_event_locked_vs_step_variability.m) -- Per-animal step variability vs % phase-locked / event-locked / both
%
% DEFINITIONS (READ, NOT REFIT -- no csp_params_* call, so the legacy_cleanup_v2
% comparability caveat does not apply)
%   phase-locked  Phaselock_metricP < 0.05 in eventlock_psth_table_4eventsPAPER2.mat
%                 (the manuscript analysis, as in script40; 21/109 runway, 30/99 ladder)
%   event-locked  PSTH_onset_sig_global & PSTH_onset_updated (38/109, 52/99; same
%                 flag as csp_fig5d_psth_by_encoding_category)
%   both          phase-locked & event-locked
%   denominators  all recorded neurons of that animal and task (as in the manuscript)
%   variability   cycle_duration_cv, one value per recording, from
%                 csp_step_cycle_variability on each Dataset
%
% STATISTICS
%   Unit of analysis = animal (n=7 runway, n=6 ladder), so Spearman across animals,
%   per task. A neuron-level binomial GLMM with a mouse random intercept is added as
%   a cross-check (cv centred within task). Paired within-animal view (6 mice in both
%   tasks): delta cv vs delta percentages.
%
% OUTPUTS (figures/)
%   text_phase_event_phase_event_per_neuron.tsv      per-neuron record: MRV, MRV z vs shuffle,
%                                            phase p, event min-p, event peak z, flags
%                                            (durable; read by script49)
%   text_phase_event_per_animal_summary.tsv          per mouse x task: cv, n, % per category
%   text_phase_eventa_step_variability_vs_locking.png/.pdf
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

p = csp_paths();
sourceMat = fullfile(char(p.outputRoot), 'eventlock_psth_table_4eventsPAPER2.mat');
loaded = load(sourceMat, 'No_SS_Cluster_ID_Table');
T = loaded.No_SS_Cluster_ID_Table;

%% tag every row with dataset_id and condition (registry join, as in script40)
registry = csp_list_datasets();
T.dataset_id = repmat({''}, height(T), 1);
T.condition = repmat({''}, height(T), 1);
for r = 1:height(registry)
    legacyRecording = csp_legacy_recording_number(registry.recording_id{r});
    condLabel = csp_legacy_condition_label(registry.condition{r});
    match = strcmp(string(T.Mouse), string(registry.mouse_id{r})) & ...
        T.Recording == legacyRecording & strcmpi(string(T.Behavior), condLabel);
    T.dataset_id(match) = registry.dataset_id(r);
    T.condition(match) = registry.condition(r);
end
if any(strcmp(T.dataset_id, ''))
    error('csp_text_phase_event_per_animal:unmatched', '%d rows could not be matched to a registry dataset.', nnz(strcmp(T.dataset_id, '')));
end

%% flag phase-locked, event-locked and both
phaseLocked = isfinite(T.Phaselock_metricP) & T.Phaselock_metricP < 0.05;
eventLocked = T.PSTH_onset_updated & T.PSTH_onset_sig_global;
bothLocked = phaseLocked & eventLocked;

%% per-neuron event-lock statistics over the 4 events
% eventMinP: smallest shuffle p across events; the flag is exactly any(p < 0.05).
% The stored per-event scores are RAW peak z-scores, not the width-qualified peak that
% the test actually uses, so score - threshold does NOT reproduce the flag (39 neurons
% disagree); only the p-values do. eventPeakZ is therefore descriptive only.
% Both are NaN where the neuron has no PSTH (spike-count gate).
eventMinP = nan(height(T), 1);
eventPeakZ = nan(height(T), 1);
for i = 1:height(T)
    pv = T.PSTH_onset_p_by_behavior{i};
    sc = T.PSTH_onset_score_by_behavior{i};
    if ~isempty(pv); eventMinP(i) = min(pv(:)); end
    if ~isempty(sc); eventPeakZ(i) = max(sc(:)); end
end
agree = isfinite(eventMinP) & ((eventMinP < 0.05) == eventLocked);
fprintf('min p < 0.05 agrees with the event-locked flag for %d / %d neurons with a p-value\n', ...
    nnz(agree), nnz(isfinite(eventMinP)));
assert(all(agree(isfinite(eventMinP))), 'csp_text_phase_event_per_animal:flagMismatch');
assert(~any(eventLocked & ~isfinite(eventMinP)), 'csp_text_phase_event_per_animal:flagWithoutP');

%% save the per-neuron record (script49 reads it)
outT = table(T.dataset_id, T.condition, T.Cluster_ID, string(T.Mouse), T.optotagging, ...
    T.Phaselock_metric, T.Zscore_phase_lock, T.Phaselock_metricP, eventMinP, eventPeakZ, ...
    phaseLocked, eventLocked, bothLocked, ...
    'VariableNames', {'dataset_id', 'condition', 'cluster_id', 'mouse', 'optotagging', ...
    'mrv', 'mrv_z_vs_shuffle', 'phaselock_p', 'event_min_p', 'event_peak_z', ...
    'phase_locked', 'event_locked', 'both_locked'});
writetable(outT, fullfile(figDir, 'text_phase_event_phase_event_per_neuron.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% per-recording step variability (cycle_duration_cv, from each Dataset)
cvTable = table(strings(0, 1), zeros(0, 1), 'VariableNames', {'dataset_id', 'cv'});
for i = 1:height(registry)
    cv = csp_step_cycle_variability(csp_load_dataset(registry.dataset_id{i}));
    cvTable(end+1, :) = {string(registry.dataset_id{i}), cv}; %#ok<SAGROW>
end

%% aggregate per mouse x task
ds = unique(T.dataset_id, 'stable');
rows = {};
for k = 1:numel(ds)
    idx = strcmp(T.dataset_id, ds{k});
    n = nnz(idx);
    cvIdx = find(cvTable.dataset_id == string(ds{k}), 1);
    if isempty(cvIdx)
        error('csp_text_phase_event_per_animal:noCv', 'No cycle_duration_cv for %s', ds{k});
    end
    rows(end+1, :) = {ds{k}, T.condition{find(idx, 1)}, char(string(T.Mouse{find(idx, 1)})), n, cvTable.cv(cvIdx), ...
        100*nnz(phaseLocked(idx))/n, 100*nnz(eventLocked(idx))/n, 100*nnz(bothLocked(idx))/n, ...
        100*nnz(phaseLocked(idx) & ~eventLocked(idx))/n, 100*nnz(eventLocked(idx) & ~phaseLocked(idx))/n, ...
        nnz(phaseLocked(idx)), nnz(eventLocked(idx)), nnz(bothLocked(idx))}; %#ok<SAGROW>
end
S = cell2table(rows, 'VariableNames', {'dataset_id', 'condition', 'mouse', 'n_neurons', 'cv', ...
    'pct_phase', 'pct_event', 'pct_both', 'pct_phase_only', 'pct_event_only', 'n_phase', 'n_event', 'n_both'});
writetable(S, fullfile(figDir, 'text_phase_event_per_animal_summary.tsv'), 'FileType', 'text', 'Delimiter', '\t');
disp(S);

%% Spearman across animals, per task
metrics = {'pct_phase', 'pct_event', 'pct_both', 'pct_phase_only', 'pct_event_only'};
conds = {'runway', 'ladder'};
fprintf('\n=== Spearman (cv vs %% of neurons), across animals ===\n');
for c = 1:numel(conds)
    sel = strcmp(S.condition, conds{c});
    for m = 1:numel(metrics)
        [rho, pv] = corr(S.cv(sel), S.(metrics{m})(sel), 'Type', 'Spearman');
        fprintf('%-7s %-15s n=%d rho=%+.2f p=%.3f\n', conds{c}, metrics{m}, nnz(sel), rho, pv);
    end
end

%% paired within-animal (mice recorded in both tasks)
fprintf('\n=== paired within-animal: delta cv vs delta %% (ladder - runway) ===\n');
mice = unique(S.mouse);
pairedMice = mice(arrayfun(@(m) any(strcmp(S.mouse, m) & strcmp(S.condition, 'runway')) && ...
    any(strcmp(S.mouse, m) & strcmp(S.condition, 'ladder')), mice));
dCv = zeros(numel(pairedMice), 1);
dPct = zeros(numel(pairedMice), numel(metrics));
for k = 1:numel(pairedMice)
    ir = strcmp(S.mouse, pairedMice{k}) & strcmp(S.condition, 'runway');
    il = strcmp(S.mouse, pairedMice{k}) & strcmp(S.condition, 'ladder');
    dCv(k) = S.cv(il) - S.cv(ir);
    for m = 1:numel(metrics)
        dPct(k, m) = S.(metrics{m})(il) - S.(metrics{m})(ir);
    end
end
for m = 1:numel(metrics)
    [rho, pv] = corr(dCv, dPct(:, m), 'Type', 'Spearman');
    fprintf('%-15s n=%d rho=%+.2f p=%.3f\n', metrics{m}, numel(dCv), rho, pv);
end

%% neuron-level binomial GLMM cross-check: flag ~ cv (centred within task) + task + (1|mouse)
fprintf('\n=== neuron-level GLMM (mouse random intercept) ===\n');
cvOfNeuron = nan(height(T), 1);
for k = 1:height(S)
    cvOfNeuron(strcmp(T.dataset_id, S.dataset_id{k})) = S.cv(k);
end
isLadder = strcmp(T.condition, 'ladder');
cvCentred = cvOfNeuron;
for c = [false true]
    cvCentred(isLadder == c) = cvOfNeuron(isLadder == c) - mean(S.cv(strcmp(S.condition, conds{1 + c})));
end
flags = {'phaseLocked', 'eventLocked', 'bothLocked'};
flagData = {phaseLocked, eventLocked, bothLocked};
for f = 1:numel(flags)
    G = table(double(flagData{f}), cvCentred, double(isLadder), categorical(string(T.Mouse)), ...
        'VariableNames', {'y', 'cv', 'ladder', 'mouse'});
    try
        mdl = fitglme(G, 'y ~ cv + ladder + (1|mouse)', 'Distribution', 'Binomial');
        coef = mdl.Coefficients(2, :);
        fprintf('%-12s cv coef=%+.2f (SE %.2f) p=%.3f\n', flags{f}, coef.Estimate, coef.SE, coef.pValue);
    catch err
        fprintf('%-12s GLMM failed: %s\n', flags{f}, err.message);
    end
end

%% figure: 2 rows (runway, ladder) x 3 columns (phase, event, both)
style = csp_figure_style();
fh = figure('Color', 'w', 'Position', [100 100 1200 700]);
cols = {'pct_phase', 'pct_event', 'pct_both'};
titles = {'phase-locked', 'event-locked', 'phase- and event-locked'};
for c = 1:numel(conds)
    sel = strcmp(S.condition, conds{c});
    for m = 1:numel(cols)
        ax = subplot(2, 3, (c-1)*3 + m);
        hold(ax, 'on');
        scatter(ax, S.cv(sel), S.(cols{m})(sel), 25 + 2*S.n_neurons(sel), [0.2 0.2 0.2], 'filled', 'MarkerFaceAlpha', 0.6);
        text(ax, S.cv(sel), S.(cols{m})(sel), strcat(" ", S.mouse(sel)), 'FontSize', 8);
        [rho, pv] = corr(S.cv(sel), S.(cols{m})(sel), 'Type', 'Spearman');
        xlabel(ax, 'step-cycle duration CV');
        ylabel(ax, '% of neurons');
        title(ax, sprintf('%s, %s: rho=%.2f, p=%.2f (n=%d mice)', conds{c}, titles{m}, rho, pv, nnz(sel)), 'FontSize', 10);
        box(ax, 'off');
    end
end
sgtitle(fh, 'Step variability vs % locked neurons (marker size ~ neurons recorded)');
exportgraphics(fh, fullfile(figDir, 'text_phase_eventa_step_variability_vs_locking.png'), 'Resolution', 200, 'BackgroundColor', 'white');
exportgraphics(fh, fullfile(figDir, 'text_phase_eventa_step_variability_vs_locking.pdf'), 'ContentType', 'vector');
close(fh);
