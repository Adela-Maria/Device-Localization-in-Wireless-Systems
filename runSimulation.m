function [RMSE, tgtposest, tgtpos, anchorpos] = runSimulation(method, spectrumMethod, anchorpos)
    % Simulează localizarea unui dispozitiv folosind TOA sau TDOA și FFT sau MUSIC
    % method: 'TOA' sau 'TDOA'
    % spectrumMethod: 'FFT' sau 'MUSIC'
    % anchorpos: matrice 3xN cu pozițiile ancorelor

    rng('default'); % Setează generatorul aleator pentru rezultate reproductibile

    %% Parametri RF
    fc = 38e9;                           % Frecvența purtătoare (Hz)
    c = physconst('LightSpeed');         % Viteza luminii
    bw = 100e6;                          % Lățimea de bandă (Hz)
    sampleRate = bw;                     % Rata de eșantionare (Hz)

    %% Parametri transmițător/recepție
    Pt = 0.1; Gtx = 20; Grx = 20; NF = 2.9;  % Putere, câștiguri, figură de zgomot

    %% Componente RF pentru simulare semnal
    antenna = phased.IsotropicAntennaElement('BackBaffled', false); % Antenă izotropă
    transmitter = phased.Transmitter('Gain', Gtx, 'PeakPower', Pt); % Transmițător RF
    radiator = phased.Radiator('Sensor', antenna, 'OperatingFrequency', fc); % Radiator RF
    collector = phased.Collector('Sensor', antenna, 'OperatingFrequency', fc); % Colector RF
    receiver = phased.Receiver('AddInputNoise', true, 'Gain', Grx, ...
        'NoiseFigure', NF, 'SampleRate', sampleRate); % Receptor RF cu zgomot
    channel = phased.FreeSpace('PropagationSpeed', c, ...
        'OperatingFrequency', fc, 'SampleRate', sampleRate, ...
        'TwoWayPropagation', false); % Model canal liber

    %% Poziții inițiale pentru țintă și ancore
    tgtpos = [8; 4; 0];                  % Poziția inițială a țintei
    tgtvel = [1; -1; 0.5];               % Viteza țintei
    tgtplatform = phased.Platform('InitialPosition', tgtpos, 'Velocity', tgtvel); % Platformă țintă

    numAnchor = size(anchorpos, 2);      % Număr de ancore
    anchorvel = zeros(3, numAnchor);     % Ancore staționare
    anchorplatform = phased.Platform('InitialPosition', anchorpos, 'Velocity', anchorvel); % Platforme ancore

    %% Configurare semnal OFDM
    N = 1024; M = 8;                     % Număr subpurtătoare și simboluri
    freqSpacing = bw / N;               % Distanța dintre subpurtătoare
    tsym = 1 / freqSpacing;             % Durata simbolului
    maxDelay = 200e-9; rmax = maxDelay * c; % Delay maxim și distanța corespunzătoare
    tcp = range2time(rmax);             % Timp de prefix ciclic
    Ncp = ceil(sampleRate * tcp);       % Număr eșantioane prefix ciclic
    tcp = Ncp / sampleRate;             % Timp prefix ajustat
    tWave = tsym + tcp; Ns = N + Ncp;   % Timp total semnal + dimensiune semnal

    %% Estimare canal
    X = cell(1, numAnchor);             % Inițializare matrice canale estimate
    useCommunicationsToolbox = false;   % Selectare metodă de modulație

    for idxAnchor = 1:numAnchor
        % Generare simboluri BPSK
        bpskSymbol = randi([0, 1], [N M]) * 2 - 1;

        if useCommunicationsToolbox
            sigmod = ofdmmod(bpskSymbol, N, Ncp); % Modulație folosind toolbox
            sig = reshape(sigmod, Ns, M);
        else
            sigmod = ifft(ifftshift(bpskSymbol, 1), [], 1); % Modulație manuală OFDM
            sig = sigmod([end - Ncp + (1:Ncp), 1:end], :); % Adăugare prefix ciclic
        end

        sig = sig / max(abs(sig), [], 'all'); % Normalizare semnal
        x = complex(zeros(size(sig)));        % Inițializare semnal recepționat

        for m = 1:M
            [tx_pos, tx_vel] = anchorplatform(tWave); % Poziție ancoră
            [rx_pos, rx_vel] = tgtplatform(tWave);    % Poziție țintă
            [~, txang] = rangeangle(rx_pos, tx_pos(:, idxAnchor)); % Unghi transmisie
            txsig = transmitter(sig);        % Semnal transmis
            radtxsig = radiator(txsig(:, m), txang); % Semnal radiat
            chansig = channel(radtxsig, tx_pos(:, idxAnchor), rx_pos, ...
                tx_vel(:, idxAnchor), rx_vel); % Semnal după propagare
            [~, rxang] = rangeangle(tx_pos(:, idxAnchor), rx_pos); % Unghi recepție
            rxsig = collector(chansig, rxang); % Semnal colectat
            x(:, m) = receiver(rxsig);        % Semnal după recepție
        end

        % Demodulare semnal OFDM
        if useCommunicationsToolbox
            xrmvcp = x((Ncp + 1):(Ncp + N), :);
            xdemod = fftshift(fft(xrmvcp, [], 1), 1);
        else
            xvec = reshape(x, Ns * M, 1);
            xdemod = ofdmdemod(xvec, N, Ncp, Ncp);
        end

        X{idxAnchor} = xdemod ./ bpskSymbol; % Estimare canal (raport semnal recepționat / transmis)
        reset(anchorplatform);              % Reset platformă ancoră
        reset(tgtplatform);                 % Reset platformă țintă
    end

    %% Selectare metodă estimare TOA/TDOA
    delayoffset = 0;
    if strcmpi(method, 'TDOA')
        delayoffset = 100e-9; % Offset necesar pentru TDOA
    end

    % Configurare obiect estimare TOA/TDOA
    if strcmpi(method, 'TOA')
        estimator = phased.TOAEstimator('PropagationSpeed', c, ...
            'Measurement', 'TOA', 'SpectrumMethod', spectrumMethod, ...
            'VarianceOutputPort', true, 'DelayOffsetInputPort', true);
    else
        estimator = phased.TOAEstimator('PropagationSpeed', c, ...
            'Measurement', 'TDOA', 'SpectrumMethod', spectrumMethod, ...
            'VarianceOutputPort', true, 'DelayOffsetInputPort', true);
    end

    % Configurări suplimentare pentru MUSIC
    if strcmpi(spectrumMethod, 'MUSIC')
        estimator.ForwardBackwardAveraging = true;
        estimator.SpatialSmoothing = ceil(N / 2);
    end

    % Aplicare estimator pentru obținerea întârzierilor
    [Y, var] = estimator(X, freqSpacing, delayoffset);

    %% Estimare poziție pe baza întârzierilor
    if strcmpi(method, 'TOA')
        tgtposest = toaposest(Y, var, anchorpos); % Estimare poziție TOA
        helperPlotTOADevicePositions(c, Y, tgtposest, anchorpos, tgtpos); % Afișare poziții
    else
        tgtposest = tdoaposest(Y, var, anchorpos); % Estimare poziție TDOA
        helperPlotTDOADevicePositions(c, Y, tgtposest, anchorpos, tgtpos); % Afișare poziții
    end

    %% Calcul RMSE (Root Mean Square Error)
    RMSE = rmse(tgtposest, tgtpos); % Eroare între poziția estimată și reală
end
