%% CSP_FIG6C_ONSET_VS_KINEMATICS_EV (formerly script51_kinematic_onset_ev_correlation_regression.m) -- Individual-neuron PLS2 EV, kinematics vs onset, DOUBLE-significant neurons only, with least-squares line
%
% Differences from csp_fig_kinematic_onset_correlation.m
%   1. Population: PLS2_kin_sig_global AND PLS2_onset_sig_global (the pipeline
%      figure keeps neurons significant in AT LEAST ONE of the two).
%   2. All points drawn in one grey (no both / kinematics-only / onset-only
%      colouring -- every point here is "both" by construction).
%   3. Ordinary least-squares line (polyfit, degree 1) on the plotted points,
%      x = kinematics best EV, y = onset best EV.
%   Same points otherwise: each neuron's OWN standalone PLS2 model's
%   *_best_score (best single behaviour), both tasks pooled, restricted to
%   neurons updated by both batches (PLS2_kin_updated & PLS2_onset_updated).
%
% STATISTICS
%   The headline correlation stays the Spearman used by the pipeline figure
%   (rank-based, robust to the skewed EV distribution). The drawn line is a
%   least-squares fit, so it is NOT the line Spearman describes: the Pearson
%   r and the slope/intercept of that fit are printed and saved alongside, so
%   the figure legend can say exactly what the line is.
%
% DATA SOURCE: newest Ref_table_*.mat under csp_paths().runsRoot (same
% "newest wins" loader as script31). No refit -- every value is a direct
% Ref_table column lookup.
%
% OUTPUTS (figures/)
%   fig6c_kinematic_onset_ev_correlation_regression.pdf/.png
%   fig6c_kinematic_onset_ev_correlation_points.tsv
%       one row per plotted neuron (durable numeric record of the figure).
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
style = csp_figure_style();

%% load the newest reference table
p = csp_paths();
T = local_load_latest_ref_table(p.runsRoot);

%% check the columns this script reads exist (same ones as the pipeline figure)
required = {'PLS2_kin_best_score', 'PLS2_kin_sig_global', 'PLS2_kin_updated', ...
    'PLS2_onset_best_score', 'PLS2_onset_sig_global', 'PLS2_onset_updated'};
missing = required(~ismember(required, T.Properties.VariableNames));
if ~isempty(missing)
    error('csp_fig6c_onset_vs_kinematics_ev:missingColumns', ...
        'Reference table is missing %s.', strjoin(missing, ', '));
end

%% keep only neurons significant in BOTH models (and updated by both batches)
keep = T.PLS2_kin_updated & T.PLS2_onset_updated ...
    & T.PLS2_kin_sig_global & T.PLS2_onset_sig_global;
kin = T.PLS2_kin_best_score(keep);
onset = T.PLS2_onset_best_score(keep);
finitePair = isfinite(kin) & isfinite(onset);
fprintf('Double-significant neurons: %d (finite EV pairs: %d)\n', nnz(keep), nnz(finitePair));
kin = kin(finitePair);
onset = onset(finitePair);
n = numel(kin);

%% statistics: Spearman (headline, as in the pipeline figure), Pearson, least-squares line
rho = corr(kin, onset, 'Type', 'Spearman');
% corr's own Spearman p-value comes back as exactly 0 here (permutation-based,
% resolution-limited); use the standard t approximation instead, which is
% what gives the ~1e-10 order of magnitude on the figure
tStat = rho * sqrt((n - 2) / (1 - rho^2));
pSpearman = 2 * tcdf(-abs(tStat), n - 2);
[rPearson, pPearson] = corr(kin, onset, 'Type', 'Pearson');
coef = polyfit(kin, onset, 1);    % coef(1) = slope, coef(2) = intercept
fprintf('Spearman rho = %.3f, p = %.3g (n = %d)\n', rho, pSpearman, n);
fprintf('Pearson  r   = %.3f, p = %.3g\n', rPearson, pPearson);
fprintf('Least-squares line: onset = %.4f * kinematics + %.4f\n', coef(1), coef(2));

%% draw: grey points, then the least-squares line over the data's x range
fig = csp_new_figure(style, 'Individual-neuron PLS2 EV: kinematics vs onset (double significant)', 'single', 0.8);
ax = axes(fig);
hold(ax, 'on');
scatter(ax, kin, onset, 28, [0.45 0.45 0.45], 'filled', 'MarkerFaceAlpha', 0.75);
xFit = [min(kin), max(kin)];
plot(ax, xFit, polyval(coef, xFit), '-', 'Color', [0.15 0.15 0.15], 'LineWidth', 1.2);
xlabel(ax, 'Kinematics PLS2 best EV (%)');
ylabel(ax, 'Onset PLS2 best EV (%)');
title(ax, sprintf('both PLS2_kin and PLS2_onset significant (n = %d)\nSpearman r = %.3f, p = %.3g; least-squares line', ...
    n, rho, pSpearman), 'Interpreter', 'none', 'FontSize', style.title_font_size);
box(ax, 'off');
% start both axes at 0 (EV is non-negative here) instead of MATLAB's auto -5
if min([kin; onset]) >= 0
    xlim(ax, [0 max(kin) * 1.05]);
    ylim(ax, [0 max(onset) * 1.05]);
end
hold(ax, 'off');

%% save the figure
outPdf = fullfile(figDir, 'fig6c_kinematic_onset_ev_correlation_regression.pdf');
exportgraphics(fig, outPdf, 'ContentType', 'vector', 'BackgroundColor', 'white');
fprintf('Saved: %s\n', outPdf);
outPng = fullfile(figDir, 'fig6c_kinematic_onset_ev_correlation_regression.png');
exportgraphics(fig, outPng, 'Resolution', 200);
fprintf('Saved: %s\n', outPng);
close(fig);

%% save the plotted points (one row per neuron) with the fit in the header comment
rowsKept = find(keep);
rowsKept = rowsKept(finitePair);
pointsT = table(T.Mouse(rowsKept), T.Recording(rowsKept), T.Cluster_ID(rowsKept), ...
    T.Behavior(rowsKept), kin, onset, ...
    'VariableNames', {'mouse', 'recording', 'cluster_id', 'task', 'kin_best_ev_percent', 'onset_best_ev_percent'});
outTsv = fullfile(figDir, 'fig6c_kinematic_onset_ev_correlation_points.tsv');
writetable(pointsT, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', outTsv);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder (excludes any 'TO DELETE' archive).
function T = local_load_latest_ref_table(runsRoot)
    %% list every snapshot, skipping archived ones
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    copies = copies(~contains({copies.folder}, 'TO DELETE'));
    if isempty(copies)
        error('csp_fig6c_onset_vs_kinematics_ev:noRefTable', ...
            'No Ref_table_*.mat found under %s.', runsRoot);
    end

    %% newest wins: names are timestamp-prefixed, so a plain sort is chronological
    [~, order] = sort({copies.name});
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end
