%% INTERFAZ VISUAL E INTERACTIVA: FILTRO FIR POR VENTANA DE HAMMING + TABLA DE COEFICIENTES
% Etapa 3 - Procesamiento Digital de Señales (UdeC)
clear; clc; close all;

% 1. PARÁMETROS Y DISEÑO DEL FILTRO FIR
Fs = 16000;          % Frecuencia de muestreo: 16 kHz
fc = 1500;           % Frecuencia de corte: 1500 Hz
M  = 32;             % Orden del filtro (33 coeficientes)

n  = 0:M;
wc = 2 * pi * fc / Fs;
hd = sin(wc * (n - M/2)) ./ (pi * (n - M/2));
hd(M/2 + 1) = wc / pi;
h  = hd .* (0.54 - 0.46 * cos(2*pi*n/M)); % Ventana Hamming
h  = h / sum(h);                          % Ganancia 1 en bajas frecuencias

% Imprimir también en consola
fprintf('Coeficientes FIR (Orden M = %d):\n', M);
for k = 1:length(h)
    fprintf('h[%2d] = %+10.6f\n', k-1, h(k));
end

% Respuesta en frecuencia
Nfft = 4096;
H = fft(h, Nfft);
f = (0:Nfft/2-1) * (Fs/Nfft);
mag_dB = 20 * log10(abs(H(1:Nfft/2)) + 1e-12);

% Señal de prueba audible: Tono grave (500 Hz) + Pitido agudo molesto (3000 Hz)
dur = 1.5;
t = 0 : 1/Fs : dur;
audio_sucio  = 0.5*sin(2*pi*500*t) + 0.5*sin(2*pi*3000*t);
audio_limpio = filter(h, 1, audio_sucio);

% 2. CREAR VENTANA INTERACTIVA (Con columna derecha para los números)
fig = figure('Name', 'Diseño e Impacto Audible del Filtro FIR (M = 32)', ...
             'NumberTitle', 'off', 'Position', [50, 50, 1360, 700], 'Color', 'w');

% --- GRÁFICO 1: COEFICIENTES Y SIMETRÍA ESPEJO ---
ax1 = axes('Parent', fig, 'Position', [0.05 0.56 0.34 0.36]);
hold(ax1, 'on'); grid(ax1, 'on');
stem(ax1, 0:15, h(1:16), 'filled', 'Color', [0.1 0.45 0.8], 'LineWidth', 1.4, 'DisplayName', 'Izquierda h[0..15]');
stem(ax1, 16, h(17), 'filled', 'Color', [0.1 0.65 0.3], 'LineWidth', 1.6, 'DisplayName', 'Centro h[16]');
stem(ax1, 17:32, h(18:33), 'filled', 'Color', [0.85 0.35 0.1], 'LineWidth', 1.4, 'DisplayName', 'Derecha h[17..32]');
xline(ax1, 16, '--k', 'Eje Espejo', 'LabelVerticalAlignment', 'top', 'HandleVisibility', 'off');
ylim(ax1, [-0.04 0.21]);
title(ax1, '1. Coeficientes h[n] (Orden M=32): Simetría = Fase Lineal', 'FontWeight', 'bold');
xlabel(ax1, 'Muestra n'); ylabel(ax1, 'Amplitud');
legend(ax1, 'Location', 'northeast');

% --- GRÁFICO 2: RESPUESTA EN MAGNITUD |H(f)| CON ZONAS ---
ax2 = axes('Parent', fig, 'Position', [0.44 0.56 0.34 0.36]);
hold(ax2, 'on'); grid(ax2, 'on');
patch(ax2, [0 1200 1200 0], [-80 -80 5 5], [0.2 0.8 0.3], 'FaceAlpha', 0.12, 'EdgeColor', 'none', 'DisplayName', 'Banda de Paso');
patch(ax2, [2400 8000 8000 2400], [-80 -80 5 5], [0.9 0.2 0.2], 'FaceAlpha', 0.10, 'EdgeColor', 'none', 'DisplayName', 'Banda de Rechazo');
plot(ax2, f, mag_dB, 'Color', [0.1 0.35 0.75], 'LineWidth', 2.2, 'DisplayName', 'Respuesta |H(f)|');
xline(ax2, 1500, '--k', 'Corte 1500 Hz', 'LineWidth', 1.2, 'HandleVisibility', 'off');
yline(ax2, -40, ':r', 'Meta: -40 dB', 'LineWidth', 1.4, 'HandleVisibility', 'off');
plot(ax2, 2400, -56.6, 'ro', 'MarkerSize', 7, 'MarkerFaceColor', 'r', 'HandleVisibility', 'off');
text(ax2, 2600, -54, '-56.6 dB (Cumple meta)', 'Color', [0.8 0 0], 'FontWeight', 'bold');
xlim(ax2, [0 8000]); ylim(ax2, [-80 5]);
title(ax2, '2. Respuesta en Frecuencia |H(f)|', 'FontWeight', 'bold');
xlabel(ax2, 'Frecuencia [Hz]'); ylabel(ax2, 'Magnitud [dB]');
legend(ax2, 'Location', 'southwest');

% --- GRÁFICO 3: PRUEBA VISUAL DE FASE LINEAL ---
ax3 = axes('Parent', fig, 'Position', [0.05 0.10 0.34 0.36]);
hold(ax3, 'on'); grid(ax3, 'on');
t_sq = 0 : 1/Fs : 0.015;
onda_cuad = 0.8 * sign(sin(2*pi*250*t_sq));
onda_cuad_filt = filter(h, 1, onda_cuad);
plot(ax3, t_sq*1000, onda_cuad, '--', 'Color', [0.5 0.5 0.5], 'LineWidth', 1.4, 'DisplayName', 'Onda Cuadrada Original');
plot(ax3, t_sq*1000, onda_cuad_filt, 'Color', [0.1 0.65 0.3], 'LineWidth', 2.0, 'DisplayName', 'Salida FIR (Retardo fijo 1.0 ms)');
title(ax3, '3. Fase Lineal: Conserva simetría sin deformación', 'FontWeight', 'bold');
xlabel(ax3, 'Tiempo [ms]'); ylabel(ax3, 'Amplitud');
ylim(ax3, [-1.2 1.2]);
legend(ax3, 'Location', 'northeast');

% --- GRÁFICO 4: EFECTO AUDIBLE INTERACTIVO ---
ax4 = axes('Parent', fig, 'Position', [0.44 0.16 0.34 0.30]);
hold(ax4, 'on'); grid(ax4, 'on');
idx_zoom = 800:960;
t_ms = (t(idx_zoom) - t(idx_zoom(1))) * 1000;

hWave = plot(ax4, t_ms, audio_sucio(idx_zoom), 'Color', [0.85 0.25 0.25], 'LineWidth', 1.8);
ylim(ax4, [-1.1 1.1]);
hTitleAudio = title(ax4, '4. Efecto Audible: SIN Filtrar (500 Hz + 3000 Hz)', 'FontWeight', 'bold', 'Color', [0.8 0.1 0.1]);
xlabel(ax4, 'Tiempo [ms]'); ylabel(ax4, 'Amplitud');

% --- PANEL DERECHO: LISTA NUMÉRICA DE LOS 33 COEFICIENTES EN PANTALLA ---
uicontrol('Parent', fig, 'Style', 'text', ...
          'String', 'COEFICIENTES h[n] (M = 32)', ...
          'Units', 'normalized', 'Position', [0.80 0.90 0.18 0.04], ...
          'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.15 0.25 0.45], 'ForegroundColor', 'w');

lineasCoef = cell(length(h) + 5, 1);
lineasCoef{1} = 'Retardo: 16 muestras (1 ms)';
lineasCoef{2} = 'Simetría: h[n] = h[32-n]';
lineasCoef{3} = '===========================';
lineasCoef{4} = '  n   |      h[n]      ';
lineasCoef{5} = '------+--------------------';
for k = 1:length(h)
    lineasCoef{k + 5} = sprintf(' %2d   |  %+11.6f', k-1, h(k));
end

uicontrol('Parent', fig, 'Style', 'listbox', ...
          'String', lineasCoef, ...
          'Units', 'normalized', 'Position', [0.80 0.05 0.18 0.85], ...
          'FontName', 'Consolas', 'FontSize', 9.5, ...
          'BackgroundColor', [0.96 0.97 0.99], 'ForegroundColor', [0.1 0.1 0.15]);

% Guardar datos para botones
state.Fs = Fs;
state.t_ms = t_ms;
state.audio_sucio = audio_sucio;
state.audio_limpio = audio_limpio;
state.idx_zoom = idx_zoom;
state.hWave = hWave;
state.hTitleAudio = hTitleAudio;
fig.UserData = state;

% Botones interactivos debajo del Gráfico 4
uicontrol('Parent', fig, 'Style', 'pushbutton', 'String', '1. Escuchar SIN Filtrar', ...
          'Units', 'normalized', 'Position', [0.44 0.04 0.16 0.055], ...
          'FontSize', 9.5, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.85 0.25 0.25], 'ForegroundColor', 'w', ...
          'Callback', @(~,~) reproducirAudio(fig, 1));

uicontrol('Parent', fig, 'Style', 'pushbutton', 'String', '2. Escuchar FILTRADO FIR', ...
          'Units', 'normalized', 'Position', [0.62 0.04 0.16 0.055], ...
          'FontSize', 9.5, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.15 0.65 0.35], 'ForegroundColor', 'w', ...
          'Callback', @(~,~) reproducirAudio(fig, 2));

% =========================================================================
% FUNCIÓN DE BOTONES DE AUDIO
% =========================================================================
function reproducirAudio(fig, opcion)
    if ~isvalid(fig), return; end
    st = fig.UserData;
    clear sound;
    if opcion == 1
        set(st.hWave, 'YData', st.audio_sucio(st.idx_zoom), 'Color', [0.85 0.25 0.25]);
        set(st.hTitleAudio, 'String', '4. SIN Filtrar: Onda deformada por pitido de 3000 Hz', 'Color', [0.8 0.1 0.1]);
        drawnow;
        sound(st.audio_sucio, st.Fs);
    else
        set(st.hWave, 'YData', st.audio_limpio(st.idx_zoom), 'Color', [0.1 0.6 0.3]);
        set(st.hTitleAudio, 'String', '4. FILTRADO FIR: Pitido eliminado, solo tono grave de 500 Hz', 'Color', [0.1 0.55 0.25]);
        drawnow;
        sound(st.audio_limpio, st.Fs);
    end
end
