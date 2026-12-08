% =========================================================================
% COMPARACIÓN DE VENTANEO EN UN SOLO PLOT: RECTANGULAR VS HANN (MATLAB)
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
N = 256;
numBins = N / 2;
fs = 16000; 
frequencies = (0:numBins-1) * (fs / N);

% Configuración de la Ventana Gráfica Unificada
figure('Name', 'Comparación Directa: Ventana Rectangular vs Hann', 'Color', 'w', 'Position', [100, 100, 900, 500]);

% Crear ambas líneas en el mismo plano cartesiano
hPlotRect = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0.85 0.325 0.098]);
hold on;
hPlotHann = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0 0.447 0.741]);
hold off;

grid on;
xlabel('Frecuencia (Hz)', 'FontSize', 11, 'FontWeight', 'bold');
ylabel('Magnitud (dB)', 'FontSize', 11, 'FontWeight', 'bold');
title('Comparación Espectral en Tiempo Real: Ventana Rectangular vs. Hann', 'FontSize', 12, 'FontWeight', 'bold');
legend({'Ventana Rectangular', 'Ventana de Hann'}, 'Location', 'northeast', 'FontSize', 10);
axis([0 fs/2 -100 20]);

disp('Analizador unificado activo. Habla o genera un tono frente al micrófono...');
flush(s, "input");

expectedLength = N + numBins; % 384 valores esperados

try
    while ishandle(hPlotRect)
        if s.NumBytesAvailable > 0
            lineData = readline(s);
            
            cleanedLine = strtrim(char(lineData));
            if ~isempty(cleanedLine)
                dataValues = str2double(strsplit(cleanedLine, ','));
                dataValues(isnan(dataValues)) = []; 
                
                if length(dataValues) >= expectedLength
                    timeBlock = dataValues(1:N);
                    timeBlock = timeBlock(:)'; 
                    
                    % --- 1. PROCESAMIENTO CON VENTANA RECTANGULAR ---
                    windowRect = ones(1, N); 
                    fftRect = fft(timeBlock .* windowRect);
                    magRect_raw = abs(fftRect(1:numBins)) * (2 / sum(windowRect)); 
                    magRect_dB = 20 * log10(magRect_raw + 1e-6);
                    
                    % --- 2. PROCESAMIENTO CON VENTANA DE HANN ---
                    windowHann = hann(N)';
                    fftHann = fft(timeBlock .* windowHann);
                    magHann_raw = abs(fftHann(1:numBins)) * (2 / sum(windowHann)); 
                    magHann_dB = 20 * log10(magHann_raw + 1e-6);
                    
                    % Actualizar ambas curvas simultáneamente
                    set(hPlotRect, 'YData', magRect_dB);
                    set(hPlotHann, 'YData', magHann_dB);
                    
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
