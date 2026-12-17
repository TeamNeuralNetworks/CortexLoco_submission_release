%% CSP_FIG6G_STACKED_BAR (formerly script61_fig6g_onset_angle_stacked_bar.m) -- Fig. 6g as a stacked bar: PLS-onset+ (angle-encoders inside, in orange), angle-only, other
%
% SEGMENTS (bottom to top, mutually exclusive)
%   onset+ track-     PLS-onset+, not an angle-encoder        pink
%   onset+ track+     PLS-onset+ AND angle-encoder            orange (placeholder, hatched by hand)
%   onset- track+     angle-encoder without PLS-onset         green
%   other             everything else (incl. onset- kin+ track-)  grey
% angle-encoder = PLS-kin+ with a significant positive step-amplitude
% correlation (amplitude_tracked in csp_fig6g_encoding_categories).
%
% DATA SOURCE (READ, NOT REFIT)
%   figures/fig6g_encoding_category_by_csn.tsv (run csp_fig6g_encoding_categories first)
%
% OUTPUTS (figures/)
%   fig6g_bar_fig6g_counts.tsv                  counts and % per group x segment
%   fig6g_bar_fig6g_onset_angle_stacked_bar.png/.pdf
% Fisher exact tests (two-sided, uncorrected) are printed, not drawn.
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');

%% load the per-neuron category table
categoryTsv = fullfile(figDir, 'fig6g_encoding_category_by_csn.tsv');
if ~isfile(categoryTsv)
    error('csp_fig6g_stacked_bar:noCategoryTable', 'Run csp_fig6g_encoding_categories first: %s not found.', categoryTsv);
end
C = readtable(categoryTsv, 'FileType', 'text', 'Delimiter', '\t');
onset = C.onset_sig == 1;
angle = C.kin_sig == 1 & C.amplitude_tracked == 1;   % angle-encoders

%% count the four segments in each of the four groups
groupNames = {'Non-optotag runway', 'Non-optotag ladder', 'CSn runway', 'CSn ladder'};
groupMask = {C.is_csn == 0 & strcmp(C.condition, 'runway'), C.is_csn == 0 & strcmp(C.condition, 'ladder'), ...
    C.is_csn == 1 & strcmp(C.condition, 'runway'), C.is_csn == 1 & strcmp(C.condition, 'ladder')};
segmentNames = {'onset+ track-', 'onset+ track+', 'onset- track+', 'other'};
segmentMask = {onset & ~angle, onset & angle, ~onset & angle, ~onset & ~angle};
counts = zeros(4, 4);   % groups x segments
for g = 1:4
    for s = 1:4
        counts(g, s) = nnz(groupMask{g} & segmentMask{s});
    end
end
nGroup = sum(counts, 2);
pct = 100 * counts ./ nGroup;

%% save and print the counts
countT = array2table([nGroup, counts, round(pct, 1)], 'RowNames', groupNames, 'VariableNames', ...
    [{'n'}, strcat('n_', segmentNames), strcat('pct_', segmentNames)]);
disp(countT);
writetable(countT, fullfile(figDir, 'fig6g_bar_fig6g_counts.tsv'), 'FileType', 'text', 'Delimiter', '\t', ...
    'WriteRowNames', true);

%% print the Fisher tests behind the figure's comparisons
nOnset = counts(:, 1) + counts(:, 2);
nAngle = counts(:, 2) + counts(:, 3);
fprintf('\nPLS-onset+ (%% of group): %s\n', sprintf('%.1f  ', 100 * nOnset ./ nGroup));
local_print_fisher('PLS-onset+, CSn vs non-optotag, runway', nOnset(3), nGroup(3), nOnset(1), nGroup(1));
local_print_fisher('PLS-onset+, CSn vs non-optotag, ladder', nOnset(4), nGroup(4), nOnset(2), nGroup(2));
local_print_fisher('PLS-onset+, CSn vs non-optotag, pooled', nOnset(3) + nOnset(4), nGroup(3) + nGroup(4), ...
    nOnset(1) + nOnset(2), nGroup(1) + nGroup(2));
local_print_fisher('PLS-onset+, non-optotag runway vs ladder', nOnset(1), nGroup(1), nOnset(2), nGroup(2));
local_print_fisher('PLS-onset+, CSn runway vs ladder', nOnset(3), nGroup(3), nOnset(4), nGroup(4));
local_print_fisher('Angle-encoders, non-optotag runway vs ladder', nAngle(1), nGroup(1), nAngle(2), nGroup(2));
local_print_fisher('Angle-encoders, CSn vs non-optotag, pooled', nAngle(3) + nAngle(4), nGroup(3) + nGroup(4), ...
    nAngle(1) + nAngle(2), nGroup(1) + nGroup(2));

%% print chi2 tests, non-optotag vs CSn across the 4 categories
% small expected counts in CSn, so a fixed-seed permutation p is printed too
fprintf('\nChi2, non-optotag vs CSn x 4 categories (empty categories dropped):\n');
local_print_chi2('runway', counts([1 3], :));
local_print_chi2('ladder', counts([2 4], :));
local_print_chi2('pooled (runway + ladder)', [counts(1, :) + counts(2, :); counts(3, :) + counts(4, :)]);
fprintf('Chi2, runway vs ladder x 4 categories:\n');
local_print_chi2('non-optotag', counts([1 2], :));
local_print_chi2('CSn', counts([3 4], :));

%% figure: percentage-stacked bars
pinkColor = [0.98 0.50 0.52];   % colours follow the current Fig. 6g
greenColor = [0.20 0.55 0.20];
greyColor = [0.75 0.75 0.75];
bothColor = [0.96 0.65 0.20];   % onset+ & angle: placeholder colour, to be hatched by hand
segmentFill = {pinkColor, bothColor, greenColor, greyColor};
xPos = [1 2 3.6 4.6];
barWidth = 0.62;

fh = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 11 7]);
ax = axes(fh, 'Units', 'centimeters', 'Position', [1.4 1.6 4.6 4.6]);
hold(ax, 'on');
xlim(ax, [0.4 5.2]);
ylim(ax, [0 100]);

for g = 1:4
    yBottom = 0;
    for s = 1:4
        yTop = yBottom + pct(g, s);
        if pct(g, s) > 0
            x0 = xPos(g) - barWidth / 2;
            x1 = xPos(g) + barWidth / 2;
            patch(ax, [x0 x1 x1 x0], [yBottom yBottom yTop yTop], segmentFill{s}, 'EdgeColor', 'none');
        end
        yBottom = yTop;
    end
    % thin outline around the whole bar, and n on top
    rectangle(ax, 'Position', [xPos(g) - barWidth / 2, 0, barWidth, 100], 'EdgeColor', 'k', 'LineWidth', 0.5);
    text(ax, xPos(g), 103, sprintf('%d', nGroup(g)), 'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'bottom', 'FontSize', 8);
end

%% axes, task labels and group labels
set(ax, 'XTick', xPos, 'XTickLabel', {'Runway', 'Ladder', 'Runway', 'Ladder'}, 'XTickLabelRotation', 30, ...
    'YTick', 0:20:100, 'FontSize', 8, 'TickDir', 'out', 'Clipping', 'off');
ylabel(ax, '% of neurons');
ax.XAxis.Visible = 'on';
box(ax, 'off');
text(ax, mean(xPos(1:2)), -24, 'Non-optotag neurons', 'HorizontalAlignment', 'center', 'FontSize', 8, ...
    'FontWeight', 'bold');
text(ax, mean(xPos(3:4)), -24, 'CS neurons', 'HorizontalAlignment', 'center', 'FontSize', 8, 'FontWeight', 'bold');

%% manual legend, swatches in stacking order (top segment first)
legendX = [5.5 5.8];
legendLabels = {'Other neurons', 'Angle-encoders, PLS-onset-', 'PLS-onset+ & angle-encoders', 'PLS-onset+'};
legendFill = {greyColor, greenColor, bothColor, pinkColor};
for k = 1:4
    yk = 88 - (k - 1) * 14;
    patch(ax, legendX([1 2 2 1]), [yk yk yk + 8 yk + 8], legendFill{k}, 'EdgeColor', 'k', 'LineWidth', 0.5);
    text(ax, legendX(2) + 0.15, yk + 4, legendLabels{k}, 'FontSize', 7, 'VerticalAlignment', 'middle');
end

%% export
exportgraphics(fh, fullfile(figDir, 'fig6g_bar_fig6g_onset_angle_stacked_bar.png'), 'Resolution', 300, ...
    'BackgroundColor', 'white');
exportgraphics(fh, fullfile(figDir, 'fig6g_bar_fig6g_onset_angle_stacked_bar.pdf'), 'ContentType', 'vector');
close(fh);

%% LOCAL_PRINT_CHI2 Pearson chi2 on a 2 x k table, with asymptotic and permutation p-values.
function local_print_chi2(label, table2xk)
    % drop categories empty in both groups (they carry no df)
    table2xk = table2xk(:, sum(table2xk, 1) > 0);
    stat = local_chi2_stat(table2xk);
    df = size(table2xk, 2) - 1;
    pAsym = 1 - chi2cdf(stat, df);
    expected = sum(table2xk, 2) * sum(table2xk, 1) / sum(table2xk(:));

    %% permutation p: shuffle category labels across neurons, fixed seed
    labels = repelem(1:size(table2xk, 2), sum(table2xk, 1))';
    nFirst = sum(table2xk(1, :));
    rng(61);
    nPerm = 100000;
    nExceed = 0;
    for k = 1:nPerm
        shuffled = labels(randperm(numel(labels)));
        % rebuild the 2 x k table: first nFirst shuffled neurons = group 1
        row1 = accumarray(shuffled(1:nFirst), 1, [size(table2xk, 2) 1])';
        permTable = [row1; sum(table2xk, 1) - row1];
        nExceed = nExceed + (local_chi2_stat(permTable) >= stat - 1e-9);
    end
    pPerm = (nExceed + 1) / (nPerm + 1);
    fprintf('  %-26s chi2(%d) = %.2f, p = %.4g (asymptotic) | p = %.4g (permutation, %d) | min expected %.1f\n', ...
        label, df, stat, pAsym, pPerm, nPerm, min(expected(:)));
end

%% LOCAL_CHI2_STAT Pearson chi2 statistic of a contingency table.
function stat = local_chi2_stat(counts)
    expected = sum(counts, 2) * sum(counts, 1) / sum(counts(:));
    stat = sum((counts(:) - expected(:)) .^ 2 ./ expected(:));
end

%% LOCAL_PRINT_FISHER Two-sided Fisher exact test of k1/n1 vs k2/n2, printed on one line.
function local_print_fisher(label, k1, n1, k2, n2)
    % 2x2 table [k1, n1-k1; k2, n2-k2], hypergeometric with fixed margins
    nTotal = n1 + n2;
    kTotal = k1 + k2;
    support = max(0, kTotal - n2):min(kTotal, n1);
    probs = hygepdf(support, nTotal, n1, kTotal);
    pObserved = hygepdf(k1, nTotal, n1, kTotal);
    p = min(1, sum(probs(probs <= pObserved * (1 + 1e-7))));
    fprintf('%-48s %d/%d (%.1f%%) vs %d/%d (%.1f%%)  p = %.4g\n', label, k1, n1, 100 * k1 / n1, ...
        k2, n2, 100 * k2 / n2, p);
end
