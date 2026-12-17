%% CSP_GROUP_CV Assign complete groups to balanced cross-validation folds.
%
%   foldIndex = csp_group_cv(trialId, 5)
%
% Every positive GROUPID value is assigned wholly to one fold. Groups are
% placed largest-first into the currently smallest fold, balancing row counts
% without randomness. The actual fold count is min(requestedFolds, nGroups).
%
    % GROUPID may identify trials or trial-contained time blocks.
%
% Author: Antoine Valera

function foldIndex = csp_group_cv(groupId, requestedFolds)
    arguments
        groupId (:,1) double
        requestedFolds (1,1) double {mustBeInteger, mustBePositive}
    end

    groups = unique(groupId(groupId > 0), 'stable');
    if numel(groups) < 2
        error('csp_group_cv:tooFewGroups', ...
            'Grouped cross-validation needs at least two positive groups.');
    end

    %% greedily assign each group, largest first, to the currently lightest fold
    nFolds = min(requestedFolds, numel(groups));
    counts = arrayfun(@(g) sum(groupId == g), groups);
    [~, order] = sort(counts, 'descend');

    groupFold = zeros(size(groups));
    foldLoad = zeros(1, nFolds);
    for k = order(:)'
        [~, fold] = min(foldLoad);
        groupFold(k) = fold;
        foldLoad(fold) = foldLoad(fold) + counts(k);
    end

    %% expand the per-group fold assignment back to one fold per row
    foldIndex = zeros(size(groupId));
    for k = 1:numel(groups)
        foldIndex(groupId == groups(k)) = groupFold(k);
    end
end
