% =========================================================================
% ESPECTRO CON ZERO-PADDING (MATLAB + ESP32-S3)
% =========================================================================

portName = 'COM3'; % Cambia por tu puerto serial correspondiente
baudRate = 500000;

% Limpiar conexiones previas
existingPorts = instrfind;
if ~isempty(existingPorts)
    delete(existingPorts);
end

s = serialport(portName, baudRate);
configureTerminator(s, "LF");

% Parámetros de configuración
N = 256;          % Muestras reales recibidas del ESP32
N_fft = 1024;     % Puntos para la FFT con Zero-Padding (Interpolación visual)
numBins = N_fft / 2;
fs = 16000; 
frequencies = (0:numBins-1) * (fs / N_fft); % Nueva resolución en frecuencia más fina

% Configuración de la Ventana Gráfica
figure('Name', 'Espectro con Zero-Padding (Hann)', 'Color', 'w', 'Position', [100, 100, 900, 500]);

hPlot = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0 0.447 0.741]);
grid on;
xlabel('Frecuencia (Hz)', 'FontSize', 11, 'FontWeight', 'bold');
ylabel('Magnitud (dB)', 'FontSize', 11, 'FontWeight', 'bold');
title('Espectro en Tiempo Real con Zero-Padding (N=256 acolchado a N_{fft}=1024)', 'FontSize', 12, 'FontWeight', 'bold');
axis([0 fs/2 -100 20]);

disp('Visualizador con Zero-Padding activo. Habla o genera un tono frente al micrófono...');
flush(s, "input");

expectedLength = N + (N/2); % 384 valores esperados del ESP32
windowHann = hann(N)';

try
    while ishandle(hPlot)
        if s.NumBytesAvailable > 0
            lineData = readline(s);
            
            cleanedLine = strtrim(char(lineData));
            if ~isempty(cleanedLine)
                dataValues = str2double(strsplit(cleanedLine, ','));
                dataValues(isnan(dataValues)) = []; 
                
                if length(dataValues) >= expectedLength
                    timeBlock = dataValues(1:N);
                    timeBlock = timeBlock(:)'; 
                    
                    % 1. Aplicar ventana de Hann a las 256 muestras originales
                    windowedTime = timeBlock .* windowHann;
                    
                    % 2. Calcular la FFT especificando N_fft (MATLAB hace el zero-padding automáticamente)
                    fftRes = fft(windowedTime, N_fft);
                    
                    % 3. Normalización y conversión a dB
                    mag_raw = abs(fftRes(1:numBins)) * (2 / sum(windowHann)); 
                    mag_dB = 20 * log10(mag_raw + 1e-6);
                    
                    % Actualizar gráfico suavizado
                    set(hPlot, 'YData', mag_dB);
                    
                    drawnow limitrate;
                end
            end
        end
    end
catch ME
    disp(['Detenido: ', ME.message]);
end

clear s;
disp('Puerto serial cerrado.');
