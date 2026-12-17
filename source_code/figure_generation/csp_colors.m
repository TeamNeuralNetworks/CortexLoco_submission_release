%% CSP_COLORS n visually distinct line colours, as an n x 3 RGB matrix.
%
%   C = csp_colors(5)
%
% Replaces the vendored 261-line linspecer. For up to 8 series it returns a
% hand-picked qualitative palette that stays distinguishable in print and for
% the common forms of colour-vision deficiency; beyond that it walks HSV, which
% is honest about the fact that more than ~8 categorical colours cannot be told
% apart anyway. If you need more than 8 series, use a different encoding.
%
% Author: Charlotte Bichara, Antoine Valera

function C = csp_colors(n)
    arguments
        n (1,1) double {mustBeInteger, mustBePositive}
    end

    %% hand-picked palette, print-safe and colour-vision-deficiency-safe
    base = [ ...
        0.00, 0.45, 0.74; ...   % blue
        0.85, 0.33, 0.10; ...   % orange-red
        0.47, 0.67, 0.19; ...   % green
        0.49, 0.18, 0.56; ...   % purple
        0.93, 0.69, 0.13; ...   % amber
        0.30, 0.75, 0.93; ...   % light blue
        0.64, 0.08, 0.18; ...   % dark red
        0.25, 0.25, 0.25];      % near-black

    if n <= size(base, 1)
        C = base(1:n, :);
        return
    end

    %% beyond 8 series, fall back to evenly spaced hues
    hues = linspace(0, 1 - 1/n, n)';
    C = hsv2rgb([hues, repmat(0.65, n, 1), repmat(0.85, n, 1)]);
end
