% =========================================================================
% MEDICIÓN DE DESEMPEÑO: TIEMPO DE CÓMPUTO Y TASA DE REFRESCO (MATLAB)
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
N_fft = 1024;     % Usando zero-padding para suavizado visual
numBins = N_fft / 2;
fs = 16000; 
frequencies = (0:numBins-1) * (fs / N_fft);

% Configuración de la Ventana Gráfica
figure('Name', 'Analizador con Medición de Desempeño (ESP32-S3)', 'Color', 'w', 'Position', [100, 100, 950, 550]);

hPlot = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0 0.447 0.741]);
grid on;
xlabel('Frecuencia (Hz)', 'FontSize', 11, 'FontWeight', 'bold');
ylabel('Magnitud (dB)', 'FontSize', 11, 'FontWeight', 'bold');
hTitle = title('Iniciando medición de desempeño...', 'FontSize', 11, 'FontWeight', 'bold');
axis([0 fs/2 -100 20]);

disp('Analizador de desempeño activo. Habla o genera un tono...');
flush(s, "input");

expectedLength = N + (N/2); 
windowHann = hann(N)';

% Variables para el cálculo de rendimiento
frameCounter = 0;
fpsTimer = tic;
currentFPS = 0;
compTimeMS = 0;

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
                    
                    % --- INICIO CRONÓMETRO DE CÓMPUTO ---
                    tStart = tic;
                    
                    windowedTime = timeBlock .* windowHann;
                    fftRes = fft(windowedTime, N_fft);
                    mag_raw = abs(fftRes(1:numBins)) * (2 / sum(windowHann)); 
                    mag_dB = 20 * log10(mag_raw + 1e-6);
                    
                    compTimeMS = toc(tStart) * 1000; % Convertir a milisegundos
                    % --- FIN CRONÓMETRO ---
                    
                    % Actualizar gráfico
                    set(hPlot, 'YData', mag_dB);
                    
                    % Contabilidad de Frames por Segundo (FPS / Tasa de refresco)
                    frameCounter = frameCounter + 1;
                    elapsedTime = toc(fpsTimer);
                    if elapsedTime >= 0.5 % Actualizar métrica cada medio segundo
                        currentFPS = frameCounter / elapsedTime;
                        frameCounter = 0;
                        fpsTimer = tic;
                    end
                    
                    % Mostrar métricas dinámicamente en el título
                    set(hTitle, 'String', sprintf('Desempeño | Cómputo FFT: %.2f ms | Tasa de Refresco: %.1f FPS', compTimeMS, currentFPS));
                    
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
