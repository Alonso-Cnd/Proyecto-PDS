%% INTERFAZ VISUAL E INTERACTIVA: FILTRO IIR BUTTERWORTH (N = 4, TRANSFORMADA BILINEAL)
% Etapa 3 - Procesamiento Digital de Señales (UdeC)
clear; clc; close all;

% 1. PARÁMETROS Y COEFICIENTES DIRECTOS H(z) = B(z) / A(z)
Fs = 16000;          % Frecuencia de muestreo: 16 kHz
fc = 1500;           % Frecuencia de corte: 1500 Hz
N  = 4;              % Orden del filtro Butterworth

% Coeficientes directos de la función de transferencia H(z) (Transformada Bilineal)
B = [0.00482434, 0.01929737, 0.02894606, 0.01929737, 0.00482434];
A = [1.00000000, -2.36951301, 2.31398841, -1.05466541, 0.18737949];

% Cálculo de Ceros, Polos y verificación de estabilidad
ceros = roots(B);
polos = roots(A);
max_radio_polo = max(abs(polos));

% Respuesta en frecuencia H(e^jw)
Nfft = 4096;
w = linspace(0, pi, Nfft);
z = exp(1j * w);
H = polyval(B, z) ./ polyval(A, z);
f = (w / (2*pi)) * Fs;
mag_dB = 20 * log10(abs(H) + 1e-12);

% Señal de prueba audible: Tono grave (500 Hz) + Pitido agudo molesto (3000 Hz)
dur = 1.5;
t = 0 : 1/Fs : dur;
audio_sucio  = 0.5*sin(2*pi*500*t) + 0.5*sin(2*pi*3000*t);
audio_limpio = filter(B, A, audio_sucio);

% 2. CREAR VENTANA INTERACTIVA
fig = figure('Name', 'Diseño e Impacto Audible del Filtro IIR Butterworth (N = 4)', ...
             'NumberTitle', 'off', 'Position', [50, 50, 1360, 700], 'Color', 'w');

% --- GRÁFICO 1: DIAGRAMA DE POLOS Y CEROS (VERIFICACIÓN DE ESTABILIDAD) ---
ax1 = axes('Parent', fig, 'Position', [0.05 0.56 0.34 0.36]);
hold(ax1, 'on'); grid(ax1, 'on'); axis(ax1, 'equal');
theta = linspace(0, 2*pi, 300);
plot(ax1, cos(theta), sin(theta), '--k', 'LineWidth', 1.2, 'DisplayName', 'Círculo Unitario |z| = 1');
xline(ax1, 0, ':k', 'HandleVisibility', 'off');
yline(ax1, 0, ':k', 'HandleVisibility', 'off');
plot(ax1, real(ceros), imag(ceros), 'bo', 'MarkerSize', 8, 'LineWidth', 1.8, 'DisplayName', 'Ceros (en z = -1)');
plot(ax1, real(polos), imag(polos), 'rx', 'MarkerSize', 10, 'LineWidth', 2.2, 'DisplayName', 'Polos (Todos |p| < 1)');
text(ax1, -0.95, 0.85, sprintf('ESTABLE: |p|_{max} = %.3f < 1', max_radio_polo), ...
     'Color', [0.1 0.55 0.2], 'FontWeight', 'bold', 'BackgroundColor', [0.92 0.99 0.94]);
xlim(ax1, [-1.3 1.3]); ylim(ax1, [-1.2 1.2]);
title(ax1, '1. Diagrama de Polos y Ceros (Estabilidad)', 'FontWeight', 'bold');
xlabel(ax1, 'Parte Real Re(z)'); ylabel(ax1, 'Parte Imaginaria Im(z)');
legend(ax1, 'Location', 'southwest');

% --- GRÁFICO 2: RESPUESTA EN MAGNITUD |H(f)| CON ZONAS ---
ax2 = axes('Parent', fig, 'Position', [0.44 0.56 0.34 0.36]);
hold(ax2, 'on'); grid(ax2, 'on');
patch(ax2, [0 1200 1200 0], [-80 -80 5 5], [0.2 0.8 0.3], 'FaceAlpha', 0.12, 'EdgeColor', 'none', 'DisplayName', 'Banda de Paso');
patch(ax2, [2400 8000 8000 2400], [-80 -80 5 5], [0.9 0.2 0.2], 'FaceAlpha', 0.10, 'EdgeColor', 'none', 'DisplayName', 'Banda de Rechazo');
plot(ax2, f, mag_dB, 'Color', [0.8 0.2 0.2], 'LineWidth', 2.2, 'DisplayName', 'Butterworth N=4 |H(f)|');
xline(ax2, 1500, '--k', 'Corte 1500 Hz (-3 dB)', 'LineWidth', 1.2, 'HandleVisibility', 'off');
yline(ax2, -40, ':r', 'Meta: -40 dB', 'LineWidth', 1.4, 'HandleVisibility', 'off');
[~, idx3k] = min(abs(f - 3000));
plot(ax2, 3000, mag_dB(idx3k), 'ro', 'MarkerSize', 7, 'MarkerFaceColor', 'r', 'HandleVisibility', 'off');
text(ax2, 3200, mag_dB(idx3k), sprintf('%.1f dB @ 3 kHz', mag_dB(idx3k)), 'Color', [0.8 0 0], 'FontWeight', 'bold');
xlim(ax2, [0 8000]); ylim(ax2, [-80 5]);
title(ax2, '2. Respuesta en Frecuencia |H(f)|', 'FontWeight', 'bold');
xlabel(ax2, 'Frecuencia [Hz]'); ylabel(ax2, 'Magnitud [dB]');
legend(ax2, 'Location', 'southwest');

% --- GRÁFICO 3: RESPUESTA A ENTRADA CUADRADA (FASE NO LINEAL) ---
ax3 = axes('Parent', fig, 'Position', [0.05 0.10 0.34 0.36]);
hold(ax3, 'on'); grid(ax3, 'on');
t_sq = 0 : 1/Fs : 0.015; % 15 ms
onda_cuad = 0.8 * sign(sin(2*pi*250*t_sq));
onda_cuad_filt = filter(B, A, onda_cuad);
plot(ax3, t_sq*1000, onda_cuad, '--', 'Color', [0.5 0.5 0.5], 'LineWidth', 1.4, 'DisplayName', 'Onda Cuadrada Original');
plot(ax3, t_sq*1000, onda_cuad_filt, 'Color', [0.85 0.35 0.1], 'LineWidth', 2.0, 'DisplayName', 'Salida IIR (Asimetría por fase no lineal)');
title(ax3, '3. Respuesta a Onda Cuadrada (Fase No Lineal)', 'FontWeight', 'bold');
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

% --- PANEL DERECHO: COEFICIENTES DIRECTOS b_k Y a_k ---
uicontrol('Parent', fig, 'Style', 'text', ...
          'String', 'COEFICIENTES IIR (N = 4)', ...
          'Units', 'normalized', 'Position', [0.80 0.90 0.18 0.04], ...
          'FontSize', 10, 'FontWeight', 'bold', ...
          'BackgroundColor', [0.55 0.15 0.15], 'ForegroundColor', 'w');

lineasIIR = {
    '=== NUMERADOR B(z) ===';
    sprintf('b0 = %+11.6f', B(1));
    sprintf('b1 = %+11.6f', B(2));
    sprintf('b2 = %+11.6f', B(3));
    sprintf('b3 = %+11.6f', B(4));
    sprintf('b4 = %+11.6f', B(5));
    '';
    '== DENOMINADOR A(z) ==';
    sprintf('a0 = %+11.6f', A(1));
    sprintf('a1 = %+11.6f', A(2));
    sprintf('a2 = %+11.6f', A(3));
    sprintf('a3 = %+11.6f', A(4));
    sprintf('a4 = %+11.6f', A(5));
    '';
    '=== POLOS EN PLANO Z ===';
    sprintf('p1,2 = %.3f +/- j%.3f', real(polos(1)), abs(imag(polos(1))));
    sprintf('       (|p| = %.4f < 1)', abs(polos(1)));
    sprintf('p3,4 = %.3f +/- j%.3f', real(polos(3)), abs(imag(polos(3))));
    sprintf('       (|p| = %.4f < 1)', abs(polos(3)));
    '';
    'ESTADO: ESTABLE';
    '(Todos dentro de |z|=1)'
};

uicontrol('Parent', fig, 'Style', 'listbox', ...
          'String', lineasIIR, ...
          'Units', 'normalized', 'Position', [0.80 0.05 0.18 0.85], ...
          'FontName', 'Consolas', 'FontSize', 9.5, ...
          'BackgroundColor', [0.99 0.96 0.96], 'ForegroundColor', [0.15 0.1 0.1]);

% Guardar datos para botones
state.Fs = Fs;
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

uicontrol('Parent', fig, 'Style', 'pushbutton', 'String', '2. Escuchar FILTRADO IIR', ...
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
        set(st.hTitleAudio, 'String', '4. FILTRADO IIR: Pitido atenuado, onda limpia de 500 Hz', 'Color', [0.1 0.55 0.25]);
        drawnow;
        sound(st.audio_limpio, st.Fs);
    end
end
