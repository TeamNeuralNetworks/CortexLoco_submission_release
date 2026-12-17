%% CSP_EDFIG6A_N_ANGLES_PER_NEURON (formerly script38_kin_nangles_per_neuron.m) -- Number of significantly-encoded joint angles per neuron, among PLS2-kinematics+ neurons only
%
% DATA SOURCE: newest Ref_table_*.mat under csp_paths().runsRoot.
%
% OUTPUTS (figures/)
%   edfig6aa_kin_nangles_per_neuron.png/.pdf
%   edfig6a_kin_nangles_summary.tsv
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
style = csp_figure_style();

p = csp_paths();
T = local_load_latest_ref_table(p.runsRoot);

taskSpecs = struct('label', {'Runway', 'Ladder'}, 'behavior', {'Catwalk', 'Ladder'});
nAngles = 6;
countsMat = zeros(numel(taskSpecs), nAngles);
nKin = zeros(numel(taskSpecs), 1);
rows = struct('task', {}, 'n_angles', {}, 'n', {}, 'pct_of_kin_pos', {}, 'n_kin_pos', {});

%% count significant angles per PLS2-kinematics+ neuron
for t = 1:numel(taskSpecs)
    inTask = strcmp(T.Behavior, taskSpecs(t).behavior);
    kinNeurons = find(inTask & T.PLS2_kin_updated & T.PLS2_kin_best_sig);
    nKin(t) = numel(kinNeurons);
    nAng = zeros(nKin(t), 1);
    for k = 1:nKin(t)
        nAng(k) = nnz(logical(T.PLS2_kin_sig_by_behavior{kinNeurons(k)}));
    end
    for a = 1:nAngles
        countsMat(t, a) = nnz(nAng == a);
        rows(end+1) = struct('task', taskSpecs(t).label, 'n_angles', a, ...
            'n', countsMat(t, a), 'pct_of_kin_pos', 100 * countsMat(t, a) / nKin(t), ...
            'n_kin_pos', nKin(t)); %#ok<AGROW>
    end
    fprintf('%s: n_PLS-kin+ = %d -- ', taskSpecs(t).label, nKin(t));
    fprintf('%s\n', strjoin(arrayfun(@(a) sprintf('%dang=%d(%.1f%%)', a, countsMat(t, a), 100*countsMat(t, a)/nKin(t)), 1:nAngles, 'UniformOutput', false), ' '));
end

summaryT = struct2table(rows);
outTsv = fullfile(figDir, 'edfig6a_kin_nangles_summary.tsv');
writetable(summaryT, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', outTsv);

%% ===================================================================
%% FIGURE 38a: % of kinematics+ neurons by number of significant angles (runway | ladder)
%% ===================================================================
fig = csp_new_figure(style, 'Number of encoded angles per PLS-kinematics neuron', 'double', 0.45);
tl = tiledlayout(fig, 1, numel(taskSpecs), 'Padding', 'compact', 'TileSpacing', 'compact');
greys = linspace(0.05, 0.85, nAngles)';
for t = 1:numel(taskSpecs)
    ax = nexttile(tl, t);
    pct = 100 * countsMat(t, :) / nKin(t);
    b = bar(ax, 1:nAngles, pct, 0.7, 'FaceColor', 'flat', 'EdgeColor', [0.1 0.1 0.1]);
    b.CData = repmat(greys, 1, 3);
    for a = 1:nAngles
        if countsMat(t, a) > 0
            text(ax, a, pct(a) + 1.5, sprintf('%d', countsMat(t, a)), 'HorizontalAlignment', 'center', ...
                'FontSize', style.font_size - 1);
        end
    end
    ylim(ax, [0 75]);
    xlim(ax, [0.4 nAngles + 0.6]);
    set(ax, 'XTick', 1:nAngles, 'FontSize', style.font_size);
    xlabel(ax, 'n of encoded angles per neuron', 'FontSize', style.font_size);
    if t == 1; ylabel(ax, '% of neurons', 'FontSize', style.font_size); end
    title(ax, sprintf('%s (n=%d PLS-kin+)', taskSpecs(t).label, nKin(t)), 'FontSize', style.title_font_size);
    box(ax, 'off');
end

outPathPng = fullfile(figDir, 'edfig6aa_kin_nangles_per_neuron.png');
exportgraphics(fig, outPathPng, 'Resolution', 200);
fprintf('Saved: %s\n', outPathPng);
outPathPdf = fullfile(figDir, 'edfig6aa_kin_nangles_per_neuron.pdf');
exportgraphics(fig, outPathPdf, 'ContentType', 'vector');
fprintf('Saved: %s\n', outPathPdf);
close(fig);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder (excludes any 'TO DELETE' archive).
function T = local_load_latest_ref_table(runsRoot)
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    copies = copies(~contains({copies.folder}, 'TO DELETE'));
    if isempty(copies)
        error('csp_edfig6a_n_angles_per_neuron:noRefTable', 'No Ref_table_*.mat found under %s.', runsRoot);
    end
    [~, order] = sort({copies.name});
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end
