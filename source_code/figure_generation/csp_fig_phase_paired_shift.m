%% CSP_FIG_PHASE_PAIRED_SHIFT Shift of the preferred phase between runway and ladder, for neurons recorded in both.
%
%   figHandle = csp_fig_phase_paired_shift(out, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). Two polar
% histograms of the shift (ladder minus runway preferred phase, wrapped to
% [-180, 180] degrees): pairs not phase locked in both tasks (25 bins) and pairs
% phase locked in both (10 bins). The title gives the number of pairs and the share
% whose shift exceeds the threshold (60 degrees by default).
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_paired_shift(out, style)
    arguments
        out struct
        style struct
    end

    P = out.paired.neurons;
    summary = out.paired.summary;
    valid = isfinite(P.shift_rad) & ~isnan(P.p_runway) & ~isnan(P.p_ladder);
    sets = {P.not_locked_both & valid, 25; ...
            P.locked_both & valid, 10};

    figHandle = csp_new_figure(style, 'Preferred phase shift of paired neurons', 'double', 0.5);
    layout = tiledlayout(figHandle, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    for s = 1:2
        pax = polaraxes(layout);
        pax.Layout.Tile = s;
        polarhistogram(pax, P.shift_rad(sets{s, 1}), sets{s, 2}, ...
            'FaceColor', style.task_colors.ladder, 'FaceAlpha', 0.7);
        pax.ThetaZeroLocation = 'right';
        pax.ThetaDir = 'counterclockwise';
        title(pax, sprintf('%s\nn = %d, %.1f%% shifted by more than %d deg', ...
            char(summary.set(s)), summary.n_shift(s), summary.pct_large_shift(s), ...
            out.paired.shift_threshold_deg), 'FontSize', style.title_font_size);
    end
end
