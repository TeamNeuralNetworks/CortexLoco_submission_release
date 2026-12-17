%% CAUSAL_EVENT_KERNEL
% Build the asymmetric causal kernel shared by the PSTH and PLS pipelines.
% Same kernel definition as paper_pls_lag_analysis so behavior and spike
% trains can be smoothed identically across the two analyses.
%
% USAGE
%   kernel = causal_event_kernel(tau_rise, tau_decay, kernel_length)
%   kernel = causal_event_kernel(tau_rise, tau_decay, kernel_length, 'sum')
%   kernel = causal_event_kernel(tau_rise, tau_decay, kernel_length, 'peak')
%
% INPUTS
%   tau_rise        rise tau in samples
%   tau_decay       decay tau in samples
%   kernel_length   number of samples in the kernel support
%   normalization   'sum'  (default) - kernel sums to 1, preserves rate units
%                   'peak'           - kernel peaks at 1, preserves delta units
%
% OUTPUT
%   kernel          [kernel_length x 1] column vector
%
% Author: Antoine Valera

function kernel = causal_event_kernel(tau_rise, tau_decay, kernel_length, normalization)
    if nargin < 4 || isempty(normalization)
        normalization = 'sum';
    end

    t = (0:kernel_length - 1)';
    kernel = (1 - exp(-t / tau_rise)) .* exp(-t / tau_decay);

    switch lower(normalization)
        case 'sum'
            kernel = kernel / sum(kernel);
        case 'peak'
            kernel = kernel / max(kernel);
        otherwise
            error('causal_event_kernel:badNormalization', ...
                'normalization must be ''sum'' or ''peak'' (got ''%s'').', normalization);
    end
end
