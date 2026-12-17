%% CSP_FIGURE_STYLE One place for every publication figure setting.
%
%   style = csp_figure_style()
%   style = csp_figure_style('font_size', 9)
%   style = csp_figure_style('behaviour_colors', struct('R_swing', '#FF0000'))
%
% Figure appearance is a property of the FIGURE layer, not of an analysis. Set
% it here and nowhere else: style living inside an analysis is what makes
% changing a font size require re-running the model fits and the shuffles.
%
% Column widths follow the usual journal single/double column measures in cm.
%
% 'behaviour_colors' overrides merge into the defaults one channel at a time,
% so passing a struct with just 'R_swing' leaves the other three channels
% untouched. Any colour setting (a behaviour channel or 'null_color') accepts
% either an RGB triplet in [0, 1] or a hex string ('#RRGGBB' or 'RRGGBB').
%
% Author: Charlotte Bichara, Antoine Valera

function style = csp_figure_style(varargin)
    style = struct();

    %% geometry
    style.single_column_cm = 8.5;
    style.double_column_cm = 17.4;
    style.default_aspect   = 0.75;    % height / width

    %% type
    style.font_name = 'Arial';
    style.font_size = 8;
    style.title_font_size = 9;
    style.line_width = 1.0;
    style.axis_line_width = 0.6;
    style.marker_size = 4;

    %% colour
    % Behaviour channels keep a fixed colour across every figure so a reader can
    % learn the mapping once. The four onset events live here directly; the six
    % fixed kinematics colours are resolved centrally in csp_behaviour_colors.
    % Override any subset via the 'behaviour_colors' name/value pair -- see the
    % header for the merge and hex-string rules.
    style.behaviour_colors = struct( ...
        'R_swing',  local_to_rgb('0073B3'), ...
        'R_stance', local_to_rgb('00B9D9'), ...
        'L_swing',  local_to_rgb('D96600'), ...
        'L_stance', local_to_rgb('FDAF6B'));
    % The two locomotor tasks keep one green each (light runway, dark ladder), as in
    % the manuscript's phase panels.
    style.task_colors = struct('runway', [133, 191, 89] / 255, 'ladder', [71, 133, 62] / 255);
    style.null_color = [0.60, 0.60, 0.60];
    style.significant_alpha = 1.0;
    style.nonsignificant_alpha = 0.35;

    %% output
    style.save_pdf = true;
    style.resolution_dpi = 300;

    style = local_apply_overrides(style, varargin{:});
end

%% LOCAL_APPLY_OVERRIDES Validate and apply name/value overrides in place.
function s = local_apply_overrides(s, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('csp_figure_style:badOverrides', 'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        value = varargin{i + 1};
        if ~isfield(s, name)
            error('csp_figure_style:unknownSetting', ...
                'Unknown figure setting ''%s''.', name);
        end
        if strcmp(name, 'behaviour_colors')
            s.behaviour_colors = local_merge_colors(s.behaviour_colors, value);
        elseif local_is_color_field(s.(name))
            s.(name) = local_to_rgb(value);
        else
            s.(name) = value;
        end
    end
end

%% LOCAL_MERGE_COLORS Merge a partial behaviour-colour struct into the defaults, one channel at a time.
function merged = local_merge_colors(defaults, overrides)
    merged = defaults;
    fields = fieldnames(overrides);
    for i = 1:numel(fields)
        merged.(fields{i}) = local_to_rgb(overrides.(fields{i}));
    end
end

%% LOCAL_IS_COLOR_FIELD True for settings stored as an RGB triplet, so a hex-string override is recognized.
function tf = local_is_color_field(value)
    tf = isnumeric(value) && isequal(size(value), [1, 3]);
end

%% LOCAL_TO_RGB Accept an RGB triplet or a hex string ('#RRGGBB' or 'RRGGBB') and return an RGB triplet in [0, 1].
function rgb = local_to_rgb(value)
    if isnumeric(value)
        rgb = value;
        return
    end
    hex = erase(char(value), '#');
    rgb = [hex2dec(hex(1:2)), hex2dec(hex(3:4)), hex2dec(hex(5:6))] / 255;
end
