function apply_z_colormap(zlim, threshold, nColors)
% APPLY_Z_COLORMAP - Apply a smooth diverging colormap centered at Z = 0
%
% This function sets a colormap for use with imagesc/pcolor/etc.
% It fades from deep blue (low Z) through white (Z = 0) to deep red (high Z).
% You can customize the max Z-score to display and the statistical threshold
% for saturation.
%
% INPUTS:
%   zlim      - scalar, maximum absolute Z-score to display (e.g., 4)
%   threshold - scalar, statistical threshold for coloring (e.g., 1.96)
%   nColors   - (optional) number of total colors in the colormap (default: 256)
%
% OUTPUT:
%   none (applies colormap and caxis directly)

    if nargin < 3
        nColors = 256;
    end

    % Ensure symmetric color axis
    caxis([-zlim, zlim]);

    % Build diverging colormap centered on 0
    nHalf = round(nColors / 2);
    
    % Define interpolation ranges
    neg = linspace(-zlim, 0, nHalf)';
    pos = linspace(0, zlim, nHalf)';
    
    % Create blue to white gradient for negative Z
    bluePart = [ ...
        interp1([-zlim, -threshold, 0], [0, 0.5, 1], neg), ...
        interp1([-zlim, -threshold, 0], [0, 0.5, 1], neg), ...
        ones(nHalf, 1) ...
    ];
    
    % Create white to red gradient for positive Z
    redPart = [ ...
        ones(nHalf, 1), ...
        interp1([0, threshold, zlim], [1, 0.5, 0], pos), ...
        interp1([0, threshold, zlim], [1, 0.5, 0], pos) ...
    ];


    cmap = [bluePart; redPart];

    % Apply colormap
    colormap(cmap);
    colorbar;

end
