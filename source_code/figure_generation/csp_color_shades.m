%% CSP_COLOR_SHADES N shades of one base colour, light to dark, hue held fixed.
%
%   C = csp_color_shades(baseColor, n)
%
% For distinguishing sub-categories that share one identity -- e.g. the
% zero/optimal/all-lag model classes within one behaviour's own colour --
% without losing the base hue's mapping to that identity elsewhere in the
% figure set. Line style or marker shape should still carry the same
% distinction redundantly (colour alone is not colour-vision-deficiency-safe
% at close hues), but as a base colour repeated at full saturation across
% several overlaid or adjacent series, differences read as invisible or as an
% unrelated colour rather than as "a family of one colour" -- see
% csp_fig_pls_traces.m's zero/optimal/all-lag lines before this existed.
%
% Varies HSV value and saturation while holding hue fixed, so every shade
% still reads as a variant of baseColor rather than a different colour.
% n odd returns baseColor itself, unchanged, as the middle shade -- e.g. for
% n=3, shade 2 of 3 IS baseColor; 1 is a lighter variant, 3 a darker one.
%
% Author: Charlotte Bichara, Antoine Valera

function C = csp_color_shades(baseColor, n)
    arguments
        baseColor (1,3) double
        n (1,1) double {mustBeInteger, mustBePositive}
    end
    if n == 1
        C = baseColor;
        return
    end

    hsvBase = rgb2hsv(baseColor);
    t = linspace(-1, 1, n)';   % -1 = lightest, 0 = baseColor itself, +1 = darkest
    v = min(1, max(0.25, hsvBase(3) - 0.28 * t));
    s = min(1, max(0.15, hsvBase(2) + 0.12 * t));
    C = hsv2rgb([repmat(hsvBase(1), n, 1), s, v]);
end
