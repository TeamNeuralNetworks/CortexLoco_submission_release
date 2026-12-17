%% CSP_PLS_CV Build outer folds from trials or trial-contained time blocks.
function [foldIndex, info] = csp_pls_cv(design, params)
    rows = design.analysis_rows;
    mode = validatestring(params.cv_unit, {'median_step', 'step', 'fixed_block', 'trial'});
    support = max(abs(design.lags_samples)) + numel(design.kernel) - 1;
    if ~isscalar(params.cv_block_size) || ~isfinite(params.cv_block_size) || ...
            params.cv_block_size < 1
        error('csp_pls_cv:badBlockSize', 'cv_block_size must be at least one sample.');
    end

    switch mode
        case 'trial'
            groups = design.trial_id(rows);
            blockSamples = NaN;
            stepSamples = median(design.step_intervals_samples, 'omitnan');
        case 'step'
            groups = design.step_id(rows);
            if any(groups <= 0)
                error('csp_pls_cv:incompleteStep', ...
                    'Step CV requires every analysis row to belong to a complete step.');
            end
            stepSamples = median(design.step_intervals_samples, 'omitnan');
            blockSamples = NaN;
        otherwise
            stepSamples = median(design.step_intervals_samples, 'omitnan');
            if strcmp(mode, 'median_step') && isfinite(stepSamples)
                blockSamples = round(stepSamples);
            else
                blockSamples = params.cv_block_size;
            end
            blockSamples = round(blockSamples);
            groups = local_block_groups(rows, design.trial_id(rows), ...
                design.segment_id(rows), blockSamples);
    end

    foldIndex = csp_group_cv(groups, params.n_folds);
    info = struct('unit', mode, 'block_samples', blockSamples, ...
        'block_ms', blockSamples / design.sr * 1000, ...
        'step_samples', stepSamples, 'step_ms', stepSamples / design.sr * 1000, ...
        'support_samples', support, 'n_units', numel(unique(groups)));
end

%% LOCAL_BLOCK_GROUPS Restart blocks at every trial/segment pair.
function groups = local_block_groups(rows, trialId, segmentId, blockSamples)
    groups = zeros(size(rows));
    nextGroup = 0;
    pairs = unique([trialId, segmentId], 'rows', 'stable');
    pairs = pairs(all(pairs > 0, 2), :);
    for k = 1:size(pairs, 1)
        in = trialId == pairs(k, 1) & segmentId == pairs(k, 2);
        sourceRows = rows(in);
        localBlock = floor((sourceRows - sourceRows(1)) / blockSamples) + 1;
        groups(in) = nextGroup + localBlock;
        nextGroup = nextGroup + max(localBlock);
    end
    if any(groups <= 0) || any(trialId <= 0)
        error('csp_pls_cv:invalidRows', ...
            'Every PLS analysis row must belong to a positive trial and segment.');
    end
end
