%% CSP_PLS_NULL_GROUPS Shift groups for segment-circular null surrogates.
%
%   groupId = csp_pls_null_groups(design)
%
% One group per behaviour segment's jointly-finite raw-target rows. Continuous
% metrics can have genuine missing samples inside a segment; keeping only the
% jointly complete rows in one group preserves that missingness pattern when
% csp_group_circular_shift rotates within it. Event targets are complete, so
% their grouping is unaffected. Shared by every canonical PLS null that
% surrogates the same design.Y_raw the same way.
%
% Author: Antoine Valera

function groupId = csp_pls_null_groups(design)
    arguments
        design struct
    end

    completeRaw = all(isfinite(design.Y_raw), 2);
    groupId = local_complete_case_groups(design.segment_id, completeRaw);
    if any(groupId(design.analysis_rows) <= 0)
        error('csp_pls_null_groups:unshiftableAnalysisRow', ...
            'An analysis row does not belong to a shiftable complete-case group.');
    end
end

%% LOCAL_COMPLETE_CASE_GROUPS One shift group per segment's jointly finite rows.
function groupId = local_complete_case_groups(segmentId, completeRows)
    groupId = zeros(size(segmentId));
    segments = unique(segmentId(segmentId > 0), 'stable');
    nextGroup = 0;
    for i = 1:numel(segments)
        rows = find(segmentId == segments(i) & completeRows);
        if numel(rows) < 2
            error('csp_pls_null_groups:completeCaseGroupTooShort', ...
                ['Segment %g has only %d jointly finite target row(s); circular ' ...
                 'surrogates require at least two.'], segments(i), numel(rows));
        end
        nextGroup = nextGroup + 1;
        groupId(rows) = nextGroup;
    end
end
