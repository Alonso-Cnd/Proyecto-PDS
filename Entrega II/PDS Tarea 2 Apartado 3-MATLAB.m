% =========================================================================
% ANALIZADOR DE ESPECTRO EN TIEMPO REAL (ESP32-S3 + MATLAB CORREGIDO)
% =========================================================================

portName = 'COM3'; % Cambia por tu puerto serial correspondiente
baudRate = 500000;

% Limpiar puertos previos
existingPorts = instrfind;
if ~isempty(existingPorts)
    delete(existingPorts);
end

s = serialport(portName, baudRate);
configureTerminator(s, "LF");

% Parámetros de configuración
N = 256;
numBins = N / 2;
fs = 16000; 
frequencies = (0:numBins-1) * (fs / N);

% Configuración de la Ventana Gráfica
figure('Name', 'Analizador de Espectro Audio - ESP32 vs MATLAB', 'Color', 'w', 'Position', [100, 100, 950, 650]);

% Panel Superior: Espectro en dB (ESP32)
subplot(2,1,1);
hPlotESP = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0 0.447 0.741]);
grid on;
xlabel('Frecuencia (Hz)', 'FontSize', 10);
ylabel('Magnitud (dB)', 'FontSize', 10);
hTitleESP = title('1. Espectro FFT (ESP32-S3) | Pico: 0 Hz', 'FontSize', 11, 'FontWeight', 'bold');
axis([0 fs/2 -20 80]); % Rango de dB ajustado para mostrar la señal correctamente

% Panel Inferior: Espectro de Referencia (MATLAB)
subplot(2,1,2);
hPlotMATLAB = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0.85 0.325 0.098]);
grid on;
xlabel('Frecuencia (Hz)', 'FontSize', 10);
ylabel('Magnitud (dB)', 'FontSize', 10);
title('2. Espectro de Referencia (MATLAB Validation)', 'FontSize', 11, 'FontWeight', 'bold');
axis([0 fs/2 -20 80]); % Mismo rango para paridad visual

disp('Analizador sincronizado. Generando gráficas...');
flush(s, "input");

try
    while ishandle(hPlotESP)
        if s.NumBytesAvailable > 0
            lineData = readline(s);
            dataValues = str2num(lineData); %#ok<ST2NM>
            
            expectedLength = N + numBins;
            
            if length(dataValues) == expectedLength
                timeBlock = dataValues(1:N);
                magESP_raw = dataValues(N+1:end);
                
                % --- 1. ESCALA EN dB (ESP32) ---
                magESP_dB = 20 * log10(magESP_raw + 1e-6);
                
                % --- 2. REFERENCIA MATLAB (Con compensación de escala N) ---
                windowMatlab = hann(N)';
                windowedTime = timeBlock .* windowMatlab;
                fftRef = fft(windowedTime);
                
                % Multiplicamos por N para igualar la magnitud sin escala de esp-dsp
                magMatlab_raw = abs(fftRef(1:numBins)) * (2 / sum(windowMatlab)); 
                magMatlab_dB = 20 * log10(magMatlab_raw + 1e-6);
                
                % --- 3. DETECCIÓN DE PICO ---
                [maxVal, maxIdx] = max(magESP_dB);
                peakFreq = frequencies(maxIdx);
                
                % Actualizar gráficos
                set(hPlotESP, 'YData', magESP_dB);
                set(hPlotMATLAB, 'YData', magMatlab_dB);
                set(hTitleESP, 'String', sprintf('1. Espectro FFT (ESP32-S3) | Pico Dominante: %.1f Hz (%.1f dB)', peakFreq, maxVal));
                
                drawnow limitrate;
            end
        end
    end
catch ME
    disp(['Detenido: ', ME.message]);
end

clear s;
disp('Puerto serial cerrado.');
