%% CSP_FIG_PLS_KERNEL_SIGNIFICANCE Same neurons, opposite prediction direction: do they agree?
%
%   figHandle = csp_fig_pls_kernel_significance(plsList, kernelList, style)
%
% PLS asks whether SPIKING predicts behaviour (per-neuron lag scan, one channel
% at a time). The event-kernel model asks whether BEHAVIOUR predicts spiking
% (all four channels jointly, csp_run_event_kernel.m). This figure checks
% whether the two directions call the same neurons "coupled to the gait cycle"
% at all -- not which channel each prefers, just whether either side finds
% anything to attribute.
%
% SIGNIFICANCE, ONE NUMBER PER NEURON PER SIDE
%   PLS side     any(null.p_value < alpha, 2)     -- any channel x lag clears
%                the null (same definition csp_fig_group_pie's pies 1 and 3 use)
%   Kernel side  null.full.p_value < alpha         -- the all-channel model
%                clears the null (csp_run_event_kernel's ev_full test: "is this
%                neuron coupled to the step cycle at all?")
% Both are the PRIMARY p-value each artifact's own long table already reports
% (results.null.p_value / results.null.full.p_value), not re-derived here, so
% this figure inherits whatever correction (default: max-statistic FWER) the
% runs it reads were built with.
%
% PLSLIST and KERNELLIST are cell arrays of loaded Results structs, one dataset
% per cell, matched by POSITION (see csp_run_pls_kernel_significance.m, which
% loads them in matching dataset_id order and calls this). Within a dataset,
% neurons are matched by cluster_id: a neuron missing from either side (a
% different min-spike exclusion, most commonly) is dropped from both, not
% treated as non-significant on the side it's missing from.
%
% Draws nothing else and loads nothing itself -- see docs/ARCHITECTURE.md's
% compute/draw boundary.
%
% Author: Antoine Valera

function figHandle = csp_fig_pls_kernel_significance(plsList, kernelList, style)
    arguments
        plsList cell
        kernelList cell
        style struct = csp_figure_style()
    end
    if numel(plsList) ~= numel(kernelList)
        error('csp_fig_pls_kernel_significance:mismatch', ...
            '%d PLS results but %d event-kernel results; they must pair one-to-one.', ...
            numel(plsList), numel(kernelList));
    end

    %% match neurons within each dataset and pool across datasets
    plsSig = false(0, 1);
    kernelSig = false(0, 1);
    condition = {};
    nDropped = 0;
    for i = 1:numel(plsList)
        pls = plsList{i};
        kernel = kernelList{i};
        [sharedIds, iPls, iKernel] = intersect(pls.cluster_ids, kernel.cluster_ids);
        nDropped = nDropped + (numel(pls.cluster_ids) - numel(sharedIds)) ...
            + (numel(kernel.cluster_ids) - numel(sharedIds));

        plsSigThis = any(pls.null.p_value(iPls, :) < pls.null.alpha, 2);
        kernelSigThis = kernel.null.full.p_value(iKernel) < kernel.null.alpha;

        plsSig = [plsSig; plsSigThis(:)];                                    %#ok<AGROW>
        kernelSig = [kernelSig; kernelSigThis(:)];                           %#ok<AGROW>
        condition = [condition; repmat({kernel.condition}, numel(sharedIds), 1)]; %#ok<AGROW>
    end

    %% four-way contingency, pooled
    n = numel(plsSig);
    both = plsSig & kernelSig;
    plsOnly = plsSig & ~kernelSig;
    kernelOnly = ~plsSig & kernelSig;
    neither = ~plsSig & ~kernelSig;
    catNames = {'Both significant', 'Spiking\rightarrowbehaviour only', ...
        'Behaviour\rightarrowspiking only', 'Neither'};
    counts = [nnz(both), nnz(plsOnly), nnz(kernelOnly), nnz(neither)];
    colors = csp_colors(4);

    %% agreement statistics: raw percent, and Cohen's kappa against chance
    percentAgreement = 100 * (nnz(both) + nnz(neither)) / n;
    pPlsSig = (nnz(both) + nnz(plsOnly)) / n;
    pKernelSig = (nnz(both) + nnz(kernelOnly)) / n;
    pExpected = pPlsSig * pKernelSig + (1 - pPlsSig) * (1 - pKernelSig);
    pObserved = (nnz(both) + nnz(neither)) / n;
    kappa = (pObserved - pExpected) / (1 - pExpected);

    figHandle = csp_new_figure(style, 'PLS vs event-kernel significance agreement', 'double', 0.5);
    tiledlayout(1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% tile 1: pooled four-way contingency
    ax = nexttile;
    b = bar(ax, categorical(catNames, catNames), counts, 0.6, 'FaceColor', 'flat');
    b.CData = colors;
    ylabel(ax, 'Neurons (n)');
    for k = 1:numel(counts)
        text(ax, k, counts(k) + 0.02 * max(counts), sprintf('%d', counts(k)), ...
            'HorizontalAlignment', 'center', 'FontSize', max(5, style.font_size - 1));
    end
    title(ax, sprintf('%d neurons matched across %d datasets', n, numel(plsList)), ...
        'FontSize', style.title_font_size);
    box(ax, 'off');

    %% tile 2: same contingency, split by condition -- gait regularity is the
    %% resource both methods draw significance from (docs/locomotor_encoding_methods.md sec 8)
    ax = nexttile;
    condList = unique(condition, 'stable');
    propMatrix = zeros(numel(condList), 4);
    condN = zeros(numel(condList), 1);
    for c = 1:numel(condList)
        inCond = strcmp(condition, condList{c});
        condN(c) = nnz(inCond);
        propMatrix(c, :) = 100 * [nnz(both(inCond)), nnz(plsOnly(inCond)), ...
            nnz(kernelOnly(inCond)), nnz(neither(inCond))] / max(1, condN(c));
    end
    bh = bar(ax, categorical(condList, condList), propMatrix, 'stacked');
    for k = 1:numel(bh)
        bh(k).FaceColor = colors(k, :);
    end
    ylabel(ax, 'Share of matched neurons (%)');
    ylim(ax, [0, 100]);
    legend(ax, bh, catNames, 'Location', 'eastoutside', 'Box', 'off');
    title(ax, 'By gait condition', 'FontSize', style.title_font_size);
    box(ax, 'off');

    sgtitle(sprintf(['Agreement = %.0f%% (\\kappa = %.2f) -- %d neurons dropped, ' ...
        'unmatched between the two runs'], percentAgreement, kappa, nDropped), ...
        'FontSize', style.title_font_size);
end
