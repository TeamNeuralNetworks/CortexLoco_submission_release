%% CSP_NEW_FIGURE Create a figure at an explicit printed size.
%
%   f = csp_new_figure(style, 'Fig. 5D preferred lag map')
%   f = csp_new_figure(style, name, 'double')        % double-column width
%   f = csp_new_figure(style, name, 18, 0.5)         % 18 cm wide, half as tall
%
% widthKind  'single' (default) | 'double' | a width in cm
% aspect     height / width; defaults to style.default_aspect
%
% WHY SET THE SIZE UP FRONT
% A figure created at the MATLAB default is roughly 15 x 11 cm on screen and is
% exported at whatever size it happens to have, so text and markers come out
% scaled by an arbitrary factor and the result looks oversized in a document.
% Fixing the size here means the font sizes in csp_figure_style are the sizes
% that actually appear on the page, and marker sizes stay comparable between
% figures instead of drifting with the window.
%
% Author: Charlotte Bichara, Antoine Valera

function figHandle = csp_new_figure(style, name, widthKind, aspect)
    arguments
        style struct
        name (1,:) char = ''
        widthKind = 'single'
        aspect (1,1) double {mustBePositive} = NaN
    end

    if isnan(aspect)
        aspect = style.default_aspect;
    end

    %% resolve the requested width, in cm, then derive the height from the aspect
    if isnumeric(widthKind)
        widthCm = widthKind;
    elseif strcmpi(widthKind, 'double')
        widthCm = style.double_column_cm;
    else
        widthCm = style.single_column_cm;
    end
    heightCm = widthCm * aspect;

    %% create the figure at that fixed printed size
    figHandle = figure('Color', 'w', 'Name', name, ...
        'Units', 'centimeters', ...
        'Position', [2, 2, widthCm, heightCm], ...
        'PaperUnits', 'centimeters', ...
        'PaperSize', [widthCm, heightCm], ...
        'PaperPosition', [0, 0, widthCm, heightCm]);

    set(figHandle, 'DefaultAxesFontName', style.font_name, ...
        'DefaultAxesFontSize', style.font_size, ...
        'DefaultAxesLineWidth', style.axis_line_width, ...
        'DefaultTextFontName', style.font_name, ...
        'DefaultTextFontSize', style.font_size);
end
