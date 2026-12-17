%% CSP_BLOCK_CV Contiguous-block cross-validation assignment.
%
%   foldIndex = csp_block_cv(nTimepoints, blockSize, nFolds)
%
% Returns an nTimepoints x 1 vector of fold numbers, assigned in contiguous
% blocks of blockSize samples dealt round-robin across folds.
%
% SCOPE
% Neural and kinematic time series are strongly autocorrelated. Splitting by
% individual timepoints puts near-identical samples in both train and test,
    % which leaks information and inflates held-out explained variance. Primary
    % PLS uses csp_pls_cv, which also respects trials, segments and gait speed.
%
% Blocks are dealt round-robin rather than as contiguous chunks so every fold
% samples the whole recording rather than one portion of it.
%
% Author: Antoine Valera

function foldIndex = csp_block_cv(nTimepoints, blockSize, nFolds)
    arguments
        nTimepoints (1,1) double {mustBeInteger, mustBePositive}
        blockSize (1,1) double {mustBeInteger, mustBePositive}
        nFolds (1,1) double {mustBeInteger, mustBePositive}
    end

    %% require enough blocks to cover every fold
    nBlocks = ceil(nTimepoints / blockSize);
    if nBlocks < nFolds
        error('csp_block_cv:tooFewBlocks', ...
            ['%d timepoints in blocks of %d gives only %d block(s), fewer than the ' ...
             '%d folds requested. Shorten blockSize or reduce nFolds.'], ...
            nTimepoints, blockSize, nBlocks, nFolds);
    end

    %% deal blocks round-robin across folds, then expand back to one fold per sample
    blockOfSample = ceil((1:nTimepoints)' / blockSize);
    foldOfBlock = mod((0:nBlocks-1)', nFolds) + 1;
    foldIndex = foldOfBlock(blockOfSample);
end
