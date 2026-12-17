%% CSP_SAVE_FIGURE Write a paper figure to the disposable figures tree.
%
%   outPath = csp_save_figure(fig, 'fig05d_pls_neuron_lag_curves')
%   outPath = csp_save_figure(fig, 'fig05d_pls_neuron_lag_curves', 'subdir', 'm0023_s01_runway')
%   outPath = csp_save_figure(fig, 'fig06d_kinematic_onset_correlation', 'root', 'runs')
%
% Figures are VIEWS, never authoritative data, so by default they go under
% figures_root (default <project>/figures) and can be deleted at any time.
% Anything a figure shows must be reconstructible from a Results artifact.
%
% The file name is the figure id given by the paper manifest. The old pipeline
% derived names by concatenating condition, animal index and a sanitized
% behaviour-selection tag inside the analysis file -- roughly fifty lines of
% string munging that made it hard to tell which PDF belonged to which panel.
%
% OPTIONS
%   'subdir'  subfolder under the chosen root, typically the dataset_id
%   'root'    'figures' (default, p.figuresRoot) or 'runs' (p.runsRoot) -- for
%             a cross-run view like csp_run_kinematic_onset_correlation that
%             reads the latest data across every run folder rather than one
%             run's own artifacts, so it belongs next to runsRoot's own
%             artifact_summary.md rather than in the disposable figures tree
%   'style'   csp_figure_style struct (for resolution / pdf toggle)
%   'formats' cellstr of extensions, default {'pdf'}
%
% Author: Charlotte Bichara, Antoine Valera

function outPath = csp_save_figure(figHandle, figureId, varargin)
    opts = local_parse(varargin{:});

    %% ensure the output subfolder exists
    p = csp_paths();
    if strcmp(opts.root, 'runs')
        baseDir = p.runsRoot;
    else
        baseDir = p.figuresRoot;
    end
    outDir = fullfile(baseDir, opts.subdir);
    if ~isfolder(outDir)
        mkdir(outDir);
    end

    drawnow;
    if ~isgraphics(figHandle)
        error('csp_save_figure:invalidFigure', ...
            'Figure handle for %s is not a valid graphics object.', figureId);
    end

    %% export once per requested format
    outPath = '';
    for i = 1:numel(opts.formats)
        ext = opts.formats{i};
        candidate = fullfile(outDir, [figureId, '.', ext]);
        exportgraphics(figHandle, candidate, 'Resolution', opts.style.resolution_dpi, ...
            'ContentType', local_content_type(ext, figHandle));
        if isempty(outPath)
            outPath = candidate;
        end
    end

    fprintf('csp_save_figure: wrote %s\n', outPath);
end

%% LOCAL_PARSE Name/value options: 'subdir', 'root', 'style', 'formats'.
function opts = local_parse(varargin)
    opts = struct('subdir', '', 'root', 'figures', 'style', csp_figure_style(), 'formats', {{'pdf'}});
    opts = csp_parse_options(opts, 'csp_save_figure', varargin);
    opts.root = validatestring(opts.root, {'figures', 'runs'});
    if ischar(opts.formats) || isstring(opts.formats)
        opts.formats = cellstr(opts.formats);
    end
end

%% LOCAL_CONTENT_TYPE Vector for line art, raster once the figure contains an image.
%
% Writing a heatmap into a vector PDF makes exportgraphics emit one path per
% pixel: it takes minutes per figure and produces a file no reader can open
% smoothly. Any figure holding an Image object is therefore rasterised at the
% style's DPI instead. Line-art panels stay vector, which is what matters for
% print.
function ct = local_content_type(ext, figHandle)
    if ~strcmpi(ext, 'pdf')
        ct = 'image';
        return
    end
    if isempty(findall(figHandle, 'Type', 'image'))
        ct = 'vector';
    else
        ct = 'image';
    end
end
