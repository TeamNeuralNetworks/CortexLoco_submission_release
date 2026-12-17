%% CSP_EDFIG5C_EVENT_KERNEL_EVENTS_PER_NEURON (formerly script42_event_kernel_nevents_per_neuron.m) -- Number of significantly-encoded gait events per neuron, among event-kernel (reverse model) coupled neurons
%
% DATA SOURCE (READ, NOT REFIT)
%   The newest runs/<run_id>/ whose manifest declares analyses 'event_kernel'
%   AND behaviour_set 'onset'. The behaviour_set filter matters: the
%   kinematics-residuals run also holds event_kernel results (joint angles, not
%   gait events), and is newer than the onset one.
%
% OUTPUTS (figures/)
%   edfig5c_kernela_event_kernel_nevents_per_neuron.png/.pdf
%   edfig5c_kernel_nevents_summary.tsv
%   edfig5c_kernel_nevents_per_neuron.tsv   per-neuron record (durable)
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

p = csp_paths();
runDir = local_find_onset_event_kernel_run(p.runsRoot);
fprintf('Reading event-kernel results from: %s\n', runDir);

%% count encoded events per coupled neuron, per condition
conditions = struct('token', {'runway', 'ladder'}, 'label', {'Runway', 'Ladder'});
nCond = numel(conditions);
countsMat = zeros(nCond, 4);
nCoupled = zeros(nCond, 1);
rows = struct('task', {}, 'n_events', {}, 'n', {}, 'pct_of_coupled', {}, 'n_coupled', {});
neuronRows = {};
for c = 1:nCond
    R = local_load_condition_results(runDir, conditions(c).token);
    [nEvents, neuronInfo] = local_events_per_coupled_neuron(R);
    nCoupled(c) = nnz(nEvents >= 1);       % figure denominator: neurons with >= 1 significant channel (ambiguous excluded)
    for e = 1:4
        countsMat(c, e) = nnz(nEvents == e);
        rows(end+1) = struct('task', conditions(c).label, 'n_events', e, 'n', countsMat(c, e), ... %#ok<AGROW>
            'pct_of_coupled', 100 * countsMat(c, e) / nCoupled(c), 'n_coupled', nCoupled(c));
    end
    for k = 1:numel(nEvents)
        neuronRows(end+1, :) = {conditions(c).token, neuronInfo.dataset{k}, neuronInfo.cluster(k), nEvents(k)}; %#ok<AGROW>
    end
    fprintf('%s: n_coupled = %d -- 1ev=%d(%.1f%%) 2ev=%d(%.1f%%) 3ev=%d(%.1f%%) 4ev=%d(%.1f%%)\n', ...
        conditions(c).label, nCoupled(c), countsMat(c,1), 100*countsMat(c,1)/nCoupled(c), ...
        countsMat(c,2), 100*countsMat(c,2)/nCoupled(c), countsMat(c,3), 100*countsMat(c,3)/nCoupled(c), ...
        countsMat(c,4), 100*countsMat(c,4)/nCoupled(c));
end
writetable(struct2table(rows), fullfile(figDir, 'edfig5c_kernel_nevents_summary.tsv'), 'FileType', 'text', 'Delimiter', '\t');
writetable(cell2table(neuronRows, 'VariableNames', {'condition', 'dataset_id', 'cluster_id', 'n_events'}), ...
    fullfile(figDir, 'edfig5c_kernel_nevents_per_neuron.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% draw the figure: Runway | Ladder, % of coupled neurons by n encoded events (1-4)
style = csp_figure_style();
greyRamp = [0.05 0.05 0.05; 0.40 0.40 0.40; 0.65 0.65 0.65; 0.85 0.85 0.85];   % 1 = darkest, as in script9
fig = csp_new_figure(style, 'Event-kernel n events per neuron', 'double', 0.42);
pctMat = 100 * countsMat ./ nCoupled;
yMax = max(pctMat(:)) * 1.25;
for c = 1:nCond
    ax = subplot(1, nCond, c);
    pct = pctMat(c, :);
    b = bar(ax, categorical({'1','2','3','4'}, {'1','2','3','4'}), pct, 0.7, 'FaceColor', 'flat');
    b.CData = greyRamp;
    hold(ax, 'on');
    for e = 1:4
        text(ax, e, pct(e) + 0.02*yMax, sprintf('%d', countsMat(c, e)), ...
            'HorizontalAlignment', 'center', 'FontSize', style.font_size - 1);
    end
    ylim(ax, [0, yMax]);
    if c == 1; ylabel(ax, '% of neurons'); end
    xlabel(ax, 'n of encoded events per neuron');
    box(ax, 'off');
    title(ax, sprintf('%s (n=%d event-kernel+)', conditions(c).label, nCoupled(c)), 'FontSize', style.title_font_size);
end
exportgraphics(fig, fullfile(figDir, 'edfig5c_kernela_event_kernel_nevents_per_neuron.png'), 'Resolution', 300, 'BackgroundColor', 'white');
exportgraphics(fig, fullfile(figDir, 'edfig5c_kernela_event_kernel_nevents_per_neuron.pdf'), 'BackgroundColor', 'white', 'ContentType', 'vector');
close(fig);

%% LOCAL FUNCTIONS

%% LOCAL_FIND_ONSET_EVENT_KERNEL_RUN Newest runs/<run_id> with analyses 'event_kernel' and behaviour_set 'onset'.
function runDir = local_find_onset_event_kernel_run(runsRoot)
    entries = dir(char(runsRoot));
    names = {entries([entries.isdir]).name};
    names = names(~ismember(names, {'.', '..', 'group'}));
    candidates = {};
    for i = 1:numel(names)
        manifestPath = fullfile(char(runsRoot), names{i}, 'manifest.txt');
        if ~isfile(manifestPath); continue; end
        text = fileread(manifestPath);
        analyses = regexp(text, 'analyses:\s*(.*)', 'tokens', 'once');
        behaviourSet = regexp(text, 'behaviour_set:\s*(\S+)', 'tokens', 'once');
        if ~isempty(analyses) && ~isempty(behaviourSet) && strcmp(behaviourSet{1}, 'onset') && ...
                any(contains(strsplit(analyses{1}, {'+', ',', ' '}), 'event_kernel'))
            candidates{end+1} = names{i}; %#ok<AGROW>
        end
    end
    if isempty(candidates)
        error('csp_edfig5c_event_kernel_events_per_neuron:noRun', 'No onset event_kernel run under %s.', runsRoot);
    end
    candidates = sort(candidates);
    runDir = fullfile(char(runsRoot), candidates{end});
end

%% LOCAL_LOAD_CONDITION_RESULTS Every positioned event-kernel Results struct for one condition's datasets.
function R = local_load_condition_results(runDir, conditionToken)
    kernelRoot = fullfile(runDir, 'data', 'event_kernel');
    available = dir(kernelRoot);
    available = setdiff({available([available.isdir]).name}, {'.', '..'});
    datasetIds = intersect(csp_list_datasets(conditionToken).dataset_id', available, 'stable');
    R = cell(1, numel(datasetIds));
    for d = 1:numel(datasetIds)
        sub = dir(fullfile(kernelRoot, datasetIds{d}));
        sub = setdiff({sub([sub.isdir]).name}, {'.', '..'});
        results = csp_load_artifact(fullfile(kernelRoot, datasetIds{d}, sub{1}, 'results.mat'), csp_results_schema('event_kernel'));
        if ~strcmp(results.window_mode, 'positioned')
            error('csp_edfig5c_event_kernel_events_per_neuron:notPositioned', '%s was fit with window_mode = ''%s'', not ''positioned''.', datasetIds{d}, results.window_mode);
        end
        R{d} = results;
    end
end

%% LOCAL_EVENTS_PER_COUPLED_NEURON Number of significant channels for each strictly-coupled neuron (window-valid, whole-model sig, any channel sig).
function [nEvents, info] = local_events_per_coupled_neuron(R)
    sig = false(0, numel(R{1}.behaviours));
    windowValid = false(0, 1);
    fullSig = false(0, 1);
    datasetOf = {};
    clusterOf = [];
    for r = 1:numel(R)
        res = R{r};
        n = numel(res.cluster_ids);
        if res.null.computed
            sig = [sig; res.null.unique.p_value < res.null.alpha]; %#ok<AGROW>
            fullSig = [fullSig; res.null.full.p_value < res.null.alpha]; %#ok<AGROW>
        else
            sig = [sig; false(n, size(sig, 2))]; %#ok<AGROW>
            fullSig = [fullSig; false(n, 1)]; %#ok<AGROW>
        end
        flag = res.window_contains_top2;
        windowValid = [windowValid; isfinite(flag) & flag == 1]; %#ok<AGROW>
        datasetOf = [datasetOf; repmat({res.dataset_id}, n, 1)]; %#ok<AGROW>
        clusterOf = [clusterOf; res.cluster_ids(:)]; %#ok<AGROW>
    end
    % coupled = window-valid + whole-model significant; "ambiguous" neurons
    % (no significant channel, n_events = 0) are kept so the durable table holds
    % the full event-kernel+ population
    coupled = find(windowValid & fullSig);
    nEvents = sum(sig(coupled, :), 2);
    info.dataset = datasetOf(coupled);
    info.cluster = clusterOf(coupled);
end
