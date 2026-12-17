%% CSP_KINEMATIC_METRIC Apply a kinematic metric to a channel or an x/y/z triplet.
%
%   out = csp_kinematic_metric(data, 'velocity', sr)
%
% INPUTS
%   data    T x 1 (single channel) or T x 3 (x,y,z triplet to pool)
%   metric  'position' | 'velocity' | 'acceleration' | 'speed'
%   sr      sampling rate of the rows (Hz)
%
% SEMANTICS
%   Single channel:  position -> the value; velocity -> d/dt (signed);
%                    speed -> |d/dt|; acceleration -> d2/dt2 (signed)
%   Pooled triplet:  position -> Euclidean magnitude;
%                    velocity and speed -> magnitude of the 3-D velocity;
%                    acceleration -> magnitude of the 3-D acceleration
%
% Author: Charlotte Bichara

function out = csp_kinematic_metric(data, metric, sr)
    arguments
        data double
        metric (1,:) char
        sr (1,1) double {mustBePositive}
    end

    dt = 1 / sr;
    nCols = size(data, 2);
    if nCols ~= 1 && nCols ~= 3
        error('csp_kinematic_metric:badShape', ...
            'data must have 1 column (single channel) or 3 columns (x,y,z triplet).');
    end

    metric = lower(metric);

    %% single channel: the metric is computed directly, signed except speed
    if nCols == 1
        switch metric
            case 'position'
                out = data;
            case 'velocity'
                out = gradient(data) / dt;
            case 'speed'
                out = abs(gradient(data) / dt);
            case 'acceleration'
                out = gradient(gradient(data) / dt) / dt;
            otherwise
                error('csp_kinematic_metric:badMetric', ...
                    'Unknown metric ''%s''. Use position, velocity, acceleration or speed.', metric);
        end
    else
        %% x/y/z triplet: differentiate per axis, then take the 3-D magnitude
        switch metric
            case 'position'
                out = sqrt(sum(data.^2, 2));
            case {'velocity', 'speed'}
                v = local_gradient_columns(data) / dt;
                out = sqrt(sum(v.^2, 2));
            case 'acceleration'
                v = local_gradient_columns(data) / dt;
                a = local_gradient_columns(v) / dt;
                out = sqrt(sum(a.^2, 2));
            otherwise
                error('csp_kinematic_metric:badMetric', ...
                    'Unknown metric ''%s''. Use position, velocity, acceleration or speed.', metric);
        end
    end
end

%% LOCAL_GRADIENT_COLUMNS Differentiate along time, column by column.
% gradient() on a matrix differentiates along ROWS, so it must be applied per
% column to differentiate along time.
function g = local_gradient_columns(m)
    g = zeros(size(m));
    for c = 1:size(m, 2)
        g(:, c) = gradient(m(:, c));
    end
end
