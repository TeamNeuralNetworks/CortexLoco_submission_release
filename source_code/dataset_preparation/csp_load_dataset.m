%% CSP_LOAD_DATASET Load a Dataset artifact, building it if absent.
%
%   ds = csp_load_dataset('m0023_s01_runway')
%   ds = csp_load_dataset('m0023_s01', 'condition', 'ladder')
%   ds = csp_load_dataset('m0023_s01_runway')    % canonical extracted Dataset
%
% This is the entry point EVERY analysis should use. It never reads source/
% directly: if the artifact is missing it delegates to csp_build_dataset, which
% is the only function permitted to cross that boundary.
%
% Custom Dataset params still exist for ad-hoc comparisons, but those are built
% through csp_build_dataset(..., 'save', false) rather than persisted as
% parallel extracted Dataset variants.
%
% Author: Charlotte Bichara

function ds = csp_load_dataset(datasetRef, varargin)
    ds = csp_build_dataset(datasetRef, varargin{:});
end
