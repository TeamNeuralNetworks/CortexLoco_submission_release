%% CSP_PSTH_FIGURE_DATA Select a scientifically labelled PSTH display statistic.
%
% Inferential figures use null-standardized rates whenever a null exists. A
% baseline z-score is only a descriptive fallback and is labelled as such; its
% scale must never be compared with the null threshold.
%
% Author: Charlotte Bichara, Antoine Valera

function [z, label, hasInference] = csp_psth_figure_data(results)
    hasInference = isfield(results, 'null') && results.null.computed && ...
        isfield(results, 'psth_null_z') && ~isempty(results.psth_null_z);
    if ~hasInference
        error('csp_psth_figure_data:missingZScore', ...
            'This figure requires a computed PSTH null distribution.');
    end
    z = results.psth_null_z;
    label = 'surrogate z';
end
