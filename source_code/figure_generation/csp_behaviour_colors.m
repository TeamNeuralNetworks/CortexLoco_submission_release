%% CSP_BEHAVIOUR_COLORS Fixed colour per behaviour channel, across every figure.
%
%   C = csp_behaviour_colors(results.behaviours)
%   C = csp_behaviour_colors(labels, csp_figure_style())
%
% Returns an N x 3 RGB matrix, one row per label.
%
% The four step channels keep the colours declared in csp_figure_style, so a
% reader learns the mapping once and it holds across panels. The six bilateral
% joint-angle targets used by the kinematics analysis also keep fixed colours,
% so right/left ankle, knee, and hip read consistently across every kinematic
% panel. Any other label falls back to csp_colors in order.
%
% Author: Charlotte Bichara, Antoine Valera

function C = csp_behaviour_colors(labels, style)
    arguments
        labels
        style struct = csp_figure_style()
    end

    %% normalize labels to a row cellstr
    if ischar(labels) || isstring(labels)
        labels = cellstr(labels);
    end
    labels = labels(:)';
    n = numel(labels);

    %% one of the fixed onset/kinematics colours if declared, else the next fallback colour
    C = nan(n, 3);
    fallback = csp_colors(max(n, 1));
    for i = 1:n
        key = local_key(labels{i});
        if isfield(style.behaviour_colors, key)
            C(i, :) = style.behaviour_colors.(key);
        else
            fixed = local_kinematics_color(labels{i});
            if ~isempty(fixed)
                C(i, :) = fixed;
            else
                C(i, :) = fallback(i, :);
            end
        end
    end
end

%% LOCAL_KEY 'R swing' -> 'R_swing', matching csp_figure_style's field names.
function key = local_key(label)
    key = matlab.lang.makeValidName(strrep(strtrim(char(label)), ' ', '_'));
end

%% LOCAL_KINEMATICS_COLOR Fixed colour per bilateral joint-angle target.
function rgb = local_kinematics_color(label)
    rgb = [];
    switch lower(strtrim(char(label)))
        case 'right_ankle [angle]'
            rgb = local_hex_to_rgb('0073B3');
        case 'right_knee [angle]'
            rgb = local_hex_to_rgb('00B9D9');
        case 'right_hip [angle]'
            rgb = local_hex_to_rgb('87E2EC');
        case 'left_ankle [angle]'
            rgb = local_hex_to_rgb('D96600');
        case 'left_knee [angle]'
            rgb = local_hex_to_rgb('FDAF6B');
        case 'left_hip [angle]'
            rgb = local_hex_to_rgb('F6DDC7');
    end
end

%% LOCAL_HEX_TO_RGB '#RRGGBB' or 'RRGGBB' to one RGB triplet in [0,1].
function rgb = local_hex_to_rgb(value)
    hex = erase(char(value), '#');
    rgb = [hex2dec(hex(1:2)), hex2dec(hex(3:4)), hex2dec(hex(5:6))] / 255;
end
