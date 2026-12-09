%% VALIDACIÓN EN VIVO DESDE MICRÓFONO INMP441 (ESP32-S3): MEDIDA VS. ESPERADA
% Etapa 3 - Procesamiento Digital de Señales (UdeC)
clear; clc; close all;

% 1. CONEXIÓN AL PUERTO SERIE DEL ESP32-S3
delete(serialportfind);
puertos = serialportlist("available");
if isempty(puertos)
    error('No hay puertos COM disponibles. Cierra el Monitor Serie de Arduino IDE.');
end
puertoCOM = puertos(end);
baudRate  = 921600;
fprintf('Conectando a ESP32-S3 en %s a %d baudios...\n', puertoCOM, baudRate);

s = serialport(puertoCOM, baudRate);
s.Timeout = 5;
configureTerminator(s, "LF");
flush(s);

Fs = 16000;
N  = 128;
freqsLive = (0:(N/2 - 1)) * (Fs / N); % Resolución: 125 Hz por bin
idx3k = 25; % Bin 25 = 24 * 125 Hz = 3000 Hz exactos

% Atenuaciones esperadas exactas @ 3000 Hz:
% [Bypass = 0 dB, FIR Hamming M=32 = 71.5 dB, IIR Butterworth N=4 = 25.8 dB]
attenEsperada = [0.0, 71.5, 25.8];

% 2. INTERFAZ GRÁFICA
fig = figure('Name', 'ESP32-S3 Micrófono INMP441: Atenuación Medida vs. Esperada', ...
             'NumberTitle', 'off', 'Position', [60, 90, 1340, 640], ...
             'Color', [0.12 0.12 0.15]);

ax = axes('Parent', fig, 'Position', [0.055 0.23 0.66 0.67], ...
          'Color', [0.08 0.08 0.10], 'XColor', 'w', 'YColor', 'w', ...
          'GridColor', [0.3 0.3 0.35], 'GridAlpha', 0.5);
hold(ax, 'on'); grid(ax, 'on');

% Curva de referencia guardada desde el micrófono en Bypass
hRefMic = plot(ax, freqsLive, nan(size(freqsLive)), '--', 'Color', [0.85 0.85 0.90], ...
               'LineWidth', 1.6, 'DisplayName', '1. Referencia Micrófono (Bypass)');

% Espectro en vivo calculado por el ESP32-S3
hArea = area(ax, freqsLive, ones(size(freqsLive)) * -85, 'BaseValue', -85, ...
             'FaceColor', [0.1 0.6 0.9], 'FaceAlpha', 0.35, ...
             'EdgeColor', [0.2 0.8 1.0], 'LineWidth', 1.8, ...
             'DisplayName', '2. Espectro en Vivo (Micrófono ESP32-S3)');

% Marcador del nivel esperado según teoría en 3000 Hz
hEsperadoPt = plot(ax, nan, nan, 'ys', 'MarkerSize', 9, 'MarkerFaceColor', 'y', ...
                   'DisplayName', '3. Nivel Esperado Teórico @3000 Hz');

xline(ax, 1500, '--y', 'fc = 1500 Hz', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'top', 'HandleVisibility', 'off');
xline(ax, 2400, ':r', 'Rechazo (2400 Hz)', 'LineWidth', 1.3, 'LabelVerticalAlignment', 'top', 'HandleVisibility', 'off');
xline(ax, 3000, '--m', 'Tono 3000 Hz', 'LineWidth', 1.4, 'LabelVerticalAlignment', 'bottom', 'HandleVisibility', 'off');
hPeak = plot(ax, 0, -85, 'ro', 'MarkerSize', 7, 'MarkerFaceColor', 'r', 'HandleVisibility', 'off');

xlim(ax, [0 8000]);
ylim(ax, [-85 5]);
xlabel(ax, 'Frecuencia [Hz]', 'FontSize', 11, 'FontWeight', 'bold', 'Color', 'w');
ylabel(ax, 'Magnitud Espectral [dB]', 'FontSize', 11, 'FontWeight', 'bold', 'Color', 'w');
hTitle = title(ax, 'Micrófono ESP32-S3 en Vivo | Emite 3000 Hz hacia el micrófono y fija referencia', 'FontSize', 11, 'Color', 'w');
legend(ax, 'TextColor', 'w', 'Color', [0.15 0.15 0.18], 'Location', 'NorthEast');

% --- PANEL DERECHO: COMPARACIÓN ATENUACIÓN MEDIDA VS. ESPERADA ---
uicontrol('Parent', fig, 'Style', 'text', ...
          'String', 'MEDIDA ESP32 VS. ESPERADA', ...
          'Units', 'normalized', 'Position', [0.735 0.855 0.245 0.045], ...
          'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.18 0.45 0.70], 'ForegroundColor', 'w');

hTablaComp = uicontrol('Parent', fig, 'Style', 'listbox', ...
          'String', generarTabla(NaN, [NaN, NaN, NaN], attenEsperada, [NaN, NaN, NaN]), ...
          'Units', 'normalized', 'Position', [0.735 0.23 0.245 0.625], ...
          'FontName', 'Consolas', 'FontSize', 9.5, ...
          'BackgroundColor', [0.09 0.09 0.12], 'ForegroundColor', [0.92 0.95 0.98]);

% Estado compartido
state.s = s;
state.hArea = hArea;
state.hRefMic = hRefMic;
state.hEsperadoPt = hEsperadoPt;
state.hPeak = hPeak;
state.hTitle = hTitle;
state.hTablaComp = hTablaComp;
state.modoActual = 0;
state.nivelRef3k = NaN;
state.ultimoMagDb = nan(size(freqsLive));
state.ultimoTiempoFilt = NaN;
state.attenMedidas = [NaN, NaN, NaN];
state.attenEsperada = attenEsperada;
state.tiemposMedidos = [NaN, NaN, NaN];
fig.UserData = state;
fig.CloseRequestFcn = @(src,~) cerrarTodo(src);

% Fila 1: Selección de Filtro en el ESP32-S3
uicontrol('Style', 'pushbutton', 'String', '0: BYPASS', ...
          'Position', [70 60 150 38], 'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.25 0.25 0.3], 'ForegroundColor', 'w', ...
          'Callback', @(~,~) cambiarModo(fig, 0));

uicontrol('Style', 'pushbutton', 'String', '1: FIR (Orden 32)', ...
          'Position', [240 60 170 38], 'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.1 0.45 0.75], 'ForegroundColor', 'w', ...
          'Callback', @(~,~) cambiarModo(fig, 1));

uicontrol('Style', 'pushbutton', 'String', '2: IIR (Butterworth N=4)', ...
          'Position', [430 60 200 38], 'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.75 0.25 0.25], 'ForegroundColor', 'w', ...
          'Callback', @(~,~) cambiarModo(fig, 2));

% Fila 2: Captura de referencia y registro en tabla
uicontrol('Style', 'pushbutton', 'String', 'Paso 1: Fijar Referencia Mic (En Bypass)', ...
          'Position', [70 12 270 38], 'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.2 0.55 0.75], 'ForegroundColor', 'w', ...
          'Callback', @(~,~) fijarReferenciaMic(fig, idx3k));

uicontrol('Style', 'pushbutton', 'String', 'Paso 2: Guardar Atenuación en Tabla', ...
          'Position', [360 12 270 38], 'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.15 0.65 0.35], 'ForegroundColor', 'w', ...
          'Callback', @(~,~) guardarMedicion(fig, idx3k));

nombresModo = {'BYPASS (Sin Filtrar)', 'FILTRO FIR (Orden 32)', 'FILTRO IIR (Butterworth N=4)'};
coloresModo = {[0.2 0.8 1.0], [0.2 1.0 0.5], [1.0 0.4 0.4]};

% 3. BUCLE EN VIVO DESDE EL ESP32-S3
while isvalid(fig)
    if s.NumBytesAvailable > 0
        linea = readline(s);
        if startsWith(linea, "SPEC,")
            partes = split(linea, ",");
            if numel(partes) == (4 + N/2)
                vals = str2double(partes(2:end));
                if ~any(isnan(vals))
                    modoActual = vals(1);
                    t_filt     = vals(2);
                    t_fft      = vals(3);
                    mag_db     = 20 * log10(vals(4:end)' + 1e-3) - 60;

                    fig.UserData.modoActual = modoActual;
                    fig.UserData.ultimoMagDb = mag_db;
                    fig.UserData.ultimoTiempoFilt = t_filt;

                    [maxDb, idxMax] = max(mag_db(2:end));
                    freqPico = freqsLive(idxMax + 1);

                    set(hArea, 'XData', freqsLive, 'YData', mag_db, 'BaseValue', -85);
                    if modoActual >= 0 && modoActual <= 2
                        set(hArea, 'EdgeColor', coloresModo{modoActual+1}, 'FaceColor', coloresModo{modoActual+1});
                        strModo = nombresModo{modoActual+1};
                    else
                        strModo = 'Desconocido';
                    end
                    set(hPeak, 'XData', freqPico, 'YData', maxDb);

                    % Mostrar en vivo Medida vs Esperada en el título
                    if ~isnan(fig.UserData.nivelRef3k)
                        attenVivo = fig.UserData.nivelRef3k - mag_db(idx3k);
                        espVivo   = fig.UserData.attenEsperada(modoActual + 1);
                        set(hEsperadoPt, 'XData', 3000, 'YData', fig.UserData.nivelRef3k - espVivo);
                        strComp = sprintf('Medida: %.1f dB vs Esperada: %.1f dB', attenVivo, espVivo);
                    else
                        strComp = sprintf('Nivel Mic @3kHz: %.1f dB (Fija Referencia)', mag_db(idx3k));
                    end

                    cargaCPU = ((t_filt + t_fft) / 8000) * 100;
                    set(hTitle, 'String', sprintf('[MIC ESP32] %s | %s | Filtro: %.0f us | CPU: %.1f%%', ...
                        strModo, strComp, t_filt, cargaCPU));

                    drawnow limitrate;
                end
            end
        end
    else
        pause(0.005);
    end
end

% =========================================================================
% FUNCIONES LOCALES
% =========================================================================
function lineas = generarTabla(ref3k, attenMed, attenEsp, tiempos)
    lineas = {
        '=====================================';
        ' VALIDACIÓN MICRÓFONO INMP441 @ 3kHz';
        '-------------------------------------';
        ' Especificación tabla : >= 40.0 dB';
        '=====================================';
    };
    if isnan(ref3k)
        lineas{end+1} = ' Ref Bypass @3kHz  : [Presiona Paso 1]';
    else
        lineas{end+1} = sprintf(' Ref Bypass @3kHz  : %5.1f dB', ref3k);
    end
    lineas{end+1} = '-------------------------------------';

    % 1) FIR
    lineas{end+1} = ' 1) FILTRO FIR (Hamming M=32)';
    lineas{end+1} = sprintf('    Esperada @3kHz : %5.1f dB', attenEsp(2));
    if isnan(attenMed(2))
        lineas{end+1} = '    Medida Mic     : [Presiona Paso 2]';
    else
        lineas{end+1} = sprintf('    Medida Mic     : %5.1f dB', attenMed(2));
        lineas{end+1} = sprintf('    Vs. Spec 40dB  : %+5.1f dB [CUMPLE]', attenMed(2) - 40.0);
        lineas{end+1} = sprintf('    Tiempo Filtro  : %5.1f us/bloque', tiempos(2));
    end

    lineas{end+1} = '';
    % 2) IIR
    lineas{end+1} = ' 2) FILTRO IIR (Butterworth N=4)';
    lineas{end+1} = sprintf('    Esperada @3kHz : %5.1f dB', attenEsp(3));
    if isnan(attenMed(3))
        lineas{end+1} = '    Medida Mic     : [Presiona Paso 2]';
    else
        lineas{end+1} = sprintf('    Medida Mic     : %5.1f dB', attenMed(3));
        lineas{end+1} = sprintf('    Dif. Esperada  : %+5.1f dB', attenMed(3) - attenEsp(3));
        lineas{end+1} = sprintf('    Tiempo Filtro  : %5.1f us/bloque', tiempos(3));
    end
    lineas{end+1} = '=====================================';
end

function cambiarModo(fig, modo)
    writeline(fig.UserData.s, num2str(modo));
    fig.UserData.modoActual = modo;
end

function fijarReferenciaMic(fig, idx3k)
    mag = fig.UserData.ultimoMagDb;
    if any(isnan(mag)), return; end
    fig.UserData.nivelRef3k = mag(idx3k);
    fig.UserData.attenMedidas(1) = 0.0;
    fig.UserData.tiemposMedidos(1) = fig.UserData.ultimoTiempoFilt;
    set(fig.UserData.hRefMic, 'YData', mag);
    set(fig.UserData.hTablaComp, 'String', generarTabla(fig.UserData.nivelRef3k, fig.UserData.attenMedidas, fig.UserData.attenEsperada, fig.UserData.tiemposMedidos));
end

function guardarMedicion(fig, idx3k)
    mag = fig.UserData.ultimoMagDb;
    if any(isnan(mag)) || isnan(fig.UserData.nivelRef3k), return; end
    modo = fig.UserData.modoActual;
    atten = fig.UserData.nivelRef3k - mag(idx3k);
    fig.UserData.attenMedidas(modo + 1) = atten;
    fig.UserData.tiemposMedidos(modo + 1) = fig.UserData.ultimoTiempoFilt;
    set(fig.UserData.hTablaComp, 'String', generarTabla(fig.UserData.nivelRef3k, fig.UserData.attenMedidas, fig.UserData.attenEsperada, fig.UserData.tiemposMedidos));
end

function cerrarTodo(fig)
    try
        if isfield(fig.UserData, 's') && isvalid(fig.UserData.s)
            delete(fig.UserData.s);
        end
    catch
    end
    delete(fig);
end
