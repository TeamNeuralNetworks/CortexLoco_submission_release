%% CSP_PLS_NULL_SURROGATE_Y One segment-circular-shift surrogate of the behaviour target.
%
%   shuffledY = csp_pls_null_surrogate_y(design, params, groupId, minShiftSamples, stream)
%
% Rotates design.Y_raw independently within each shift group (one offset per
% group, shared across every behaviour channel so relative gait timing within
% a segment survives), reapplies the production behaviour filter when
% params.smooth_behaviour, and reapplies residualization when the design was
% built with it. Shared by the canonical PLS null implementation, which must
% surrogate identically whenever the same shuffled Y is being tested.
%
% Author: Antoine Valera

function shuffledY = csp_pls_null_surrogate_y(design, params, groupId, minShiftSamples, stream)
    arguments
        design struct
        params struct
        groupId (:,1) double
        minShiftSamples (1,1) double
        stream RandStream
    end

    shiftedRaw = csp_group_circular_shift(design.Y_raw, groupId, stream, minShiftSamples);
    if params.smooth_behaviour
        shuffledY = csp_segment_filter(shiftedRaw, design.kernel, design.segment_id);
    else
        shuffledY = shiftedRaw;
    end
    if isfield(design, 'residualized') && design.residualized
        shuffledY = csp_residualize_behaviour(shuffledY, design.segment_id, design.sr, ...
            'lambda', local_field(params, 'residualize_lambda'), ...
            'max_lag_ms', local_field(params, 'residualize_max_lag_ms'));
    end
    if any(~isfinite(shuffledY(design.analysis_rows, :)), 'all')
        error('csp_pls_null_surrogate_y:nonfiniteTarget', ...
            'A circular surrogate produced a nonfinite analysis target.');
    end
end

%% LOCAL_FIELD A struct field's value, or [] if the field is absent.
function value = local_field(s, name)
    value = [];
    if isfield(s, name)
        value = s.(name);
    end
end
