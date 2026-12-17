Recording_Database
% sorted info
dataPath = List_Recordings{2};

spk = loadKSdir(dataPath);
clusters = spk.cids(spk.cgs == 2);

%Sel_clu = 30%[23, 18, 19] % Used for current illustration %:length(clusters)  (4 was removed)
figure;
tiledlayout('flow')
for Sel_clu = 1:length(clusters)
    Spike_time = spk.st(spk.clu == clusters(Sel_clu));
    
    % Exemple de spike times en secondes
    spike_times = Spike_time'; % remplacer par vos données
    
    % Paramètres pour l'autocorrélogramme
    bin_size = 0.001; % Taille des bins en secondes (par ex., 1 ms)
    max_lag = 0.05; % Lag maximal en secondes (par ex., 50 ms)
    
    % Calcul des différences temporelles (cross-differences)
    lags = -max_lag:bin_size:max_lag; % vecteur de lags
    auto_corr = zeros(1, length(lags)); % initialisation
    
    % Remplir l'autocorrélogramme
    for i = 1:length(spike_times)
        differences = spike_times - spike_times(i); % différences temporelles
        % Bin des différences
        auto_corr = auto_corr + histcounts(differences, [lags, lags(end) + bin_size]);
    end
    
    % Normalisation optionnelle
    center_idx = ceil(length(lags)/2); % Trouver l'indice central (entier)
    auto_corr(center_idx) = 0; % enlever la valeur au lag 0 (auto-self spike)
    auto_corr = auto_corr / length(spike_times); % normalisation par le nombre total de spikes
    
    % Plot
    ax = nexttile;
    bar(lags, auto_corr, 'histc'); % histogramme
    xlabel('Lag (s)');
    ylabel('Counts');
    title('Autocorrelogram');
    xlim([-max_lag, max_lag]);
end

%%
Tagged = find(tableOpto.optotagged == 1);

Tagged_In = find(tableOpto.optotagged_indirect == 1);

Spike_time1 = spk.st(spk.clu == clusters(Tagged(7)));
for neun = 1:length(Tagged_In)
    Spike_time2 = spk.st(spk.clu == clusters(Tagged_In(neun)));
    
    % Exemple de spike times pour deux unités
    spike_times_1 = Spike_time1; % Série 1
    spike_times_2 = Spike_time2; % Série 2
    
    % Paramètres du cross-corrélogramme
    bin_size = 0.001; % Taille des bins (1 ms)
    max_lag = 0.05; % Lag maximal (50 ms)
    
    % Calcul des lags
    lags = -max_lag:bin_size:max_lag; % vecteur de lags
    cross_corr = zeros(1, length(lags)); % Initialisation
    
    % Calcul des lags entre chaque spike de spike_times_1 et spike_times_2
    for i = 1:length(spike_times_1)
        differences = spike_times_2 - spike_times_1(i); % Lags relatifs
        % Histogramme des lags
        cross_corr = cross_corr + histcounts(differences, [lags, lags(end) + bin_size]);
    end
    
    % Normalisation optionnelle
    cross_corr = cross_corr / (length(spike_times_1) * length(spike_times_2)); % Par produit des spikes
    
    % Plot
    figure;
    bar(lags, cross_corr, 'histc'); % Histogramme
    xlabel('Lag (s)');
    ylabel('Counts (normalized)');
    title('Cross-correlogram');
    xlim([-max_lag, max_lag]);
end