
 function simpleLocalizationGUI()
    % Creează fereastra principală mai mare
    fig = uifigure('Name','Simulare Localizare Wireless','Position',[100 100 1000 700], 'Color', [0.6 0.7 0.8]);

    % Titlu interfață
    uilabel(fig,'Text','Device Localization in Wireless Systems',...
             'FontSize',18,'FontWeight','bold','Position',[250 660 600 30],...
             'FontColor','black','HorizontalAlignment','center','BackgroundColor',[0.6 0.7 0.8]);

    % Dropdown pentru metoda de localizare
    uilabel(fig,'Text','Alege metoda:','Position',[30 620 100 22],'FontWeight','bold', 'FontColor','white','BackgroundColor',[0.1 0.1 0.2]);
    ddMethod = uidropdown(fig,'Items',{'TOA','TDOA'},'Tag','method','Position',[140 620 100 22],...
                      'FontColor','white','BackgroundColor',[0.2 0.2 0.3],'ValueChangedFcn',@updateImage);


    % Dropdown pentru metoda spectrală
    uilabel(fig,'Text','Alege spectrul:','Position',[30 580 100 22],'FontWeight','bold', 'FontColor','white','BackgroundColor',[0.1 0.1 0.2]);
    ddSpectrum = uidropdown(fig,'Items',{'FFT','MUSIC'},'Tag','spectrum','Position',[140 580 100 22],'FontColor','white','BackgroundColor',[0.2 0.2 0.3]);

    % Dropdown pentru numărul de ancore
    uilabel(fig,'Text','Număr ancore:','Position',[30 540 100 22],'FontWeight','bold', 'FontColor','white','BackgroundColor',[0.1 0.1 0.2]);
    ddAnchors = uidropdown(fig,'Items',{'3','4','5'},'Position',[140 540 100 22],'Tag','numAnchors','FontColor','white','BackgroundColor',[0.2 0.2 0.3]);

    % Label rezultat RMSE
    lblResult = uilabel(fig,'Text','RMSE: -','Tag','output','Position',[500 280 200 22],'FontSize',14,'FontColor','white','FontWeight','bold','BackgroundColor',[0.1 0.1 0.2]);

    % Axă pentru graficul de poziții (mai mic)
    ax = uiaxes(fig,'Position',[300 320 650 320],'Tag','plotAxes');
    title(ax, 'Poziții Estimare vs Poziție Reală');
    xlabel(ax, 'Coordonata X (m)'); ylabel(ax, 'Coordonata Y (m)'); grid(ax, 'on');

    % Imagine metodei TOA/TDOA (mai mare)
    imgAxes = uiaxes(fig,'Position',[20 240 260 260],'XTick',[],'YTick',[]);
    updateImage(); % Inițial

    % Tabel istoric RMSE
    tbl = uitable(fig,'Data',{},'ColumnName',{'Metoda','Spectru','Ancore','RMSE'},'Position',[20 20 960 200],'Tag','historyTable','BackgroundColor',[0.9 0.9 0.95]);

    % Buton de rulare simulare
    uibutton(fig,'Text','Resetare','Position',[500 250 100 30],'ButtonPushedFcn', @onReset, 'BackgroundColor',[0.8 0.2 0.2], 'FontWeight','bold','FontColor','white');
    uibutton(fig,'Text','Rulează Simularea','Position',[140 500 120 30],'ButtonPushedFcn', @onRunSim, 'BackgroundColor',[0.2 0.6 1], 'FontWeight','bold','FontColor','white');

    % Actualizează imaginea când se schimbă metoda
    function updateImage(~, ~)
        method = ddMethod.Value;
        cla(imgAxes);
        if strcmpi(method,'TOA')
            img = imread('TOA.png');
        else
            img = imread('TDOA.png');
        end
        imshow(img,'Parent',imgAxes);
    end

    % Funcție apelată la resetare
    function onReset(~, ~)
        cla(ax); % șterge graficul
        cla(imgAxes); % șterge imaginea
        tbl.Data = {}; % golește tabelul
        lblResult.Text = 'RMSE: -';
        lblResult.FontColor = 'white';
        updateImage(); % reafișează imaginea
    end

    % Funcție apelată la simulare
    function onRunSim(~, ~)
        method = ddMethod.Value;
        spectrum = ddSpectrum.Value;
        numAnchors = str2double(ddAnchors.Value);

        % Verificare condiții minime pentru TOA/TDOA
        if strcmpi(method,'TOA') && numAnchors < 3
            uialert(fig,'Pentru TOA sunt necesare cel puțin 3 ancore.','Eroare'); return;
        elseif strcmpi(method,'TDOA') && numAnchors < 4
            uialert(fig,'Pentru TDOA sunt necesare cel puțin 4 ancore.','Eroare'); return;
        end

        % Poziții implicite ale ancorelor (maxim 5)
        allAnchors = [0 30 10 20 15; 10 -5 -20 15 10; 4 -10 10 5 -20];
        anchorpos = allAnchors(:,1:numAnchors);

        % Apel funcție simulare
        [RMSE, tgtposest, tgtpos, ~] = runSimulation(method, spectrum, anchorpos);

        % Afișare rezultat RMSE
        if RMSE < 1
            lblResult.FontColor = 'green';
        elseif RMSE < 2
            lblResult.FontColor = [1 0.6 0];
        else
            lblResult.FontColor = 'red';
        end
        lblResult.Text = sprintf('RMSE: %.4f metri', RMSE);

        % Plotare poziții cu etichete explicative
        cla(ax);
        hold(ax, 'on');
        plot(ax, anchorpos(1,:), anchorpos(2,:), 'bo', 'DisplayName','Ancore (cerc albastru)');
        plot(ax, tgtpos(1), tgtpos(2), 'g*', 'MarkerSize',10, 'DisplayName','Poziție Reală (stea verde)');
        text(ax, tgtpos(1)+0.5, tgtpos(2), 'Reală', 'Color', 'green', 'FontSize', 10);
        plot(ax, tgtposest(1), tgtposest(2), 'r*', 'MarkerSize',10, 'DisplayName','Poziție Estimată (stea roșie)');
        text(ax, tgtposest(1)+0.5, tgtposest(2), 'Estimată', 'Color', 'red', 'FontSize', 10);
        legend(ax, 'Location','best');
        hold(ax, 'off');

        % Actualizare tabel istoric
        oldData = tbl.Data;
        newRow = {method, spectrum, numAnchors, round(RMSE,4)};
        tbl.Data = [oldData; newRow];
    end
end
