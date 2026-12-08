% =========================================================================
% ESPECTROGRAMA STFT + DETECTOR DE NOTAS EN TIEMPO REAL (MATLAB + ESP32-S3)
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

% Parámetros de la STFT
N = 256;          % Tamaño de la ventana / FFT
H = 64;           % Hop size (75% solapamiento)
fs = 16000;       % Frecuencia de muestreo
numBins = N / 2;  % Frecuencias positivas (128 bins)
numFrames = 200;  % Columnas históricas en el espectrograma

% Inicializar matriz del espectrograma
specMatrix = zeros(numBins, numFrames);
windowHann = hann(N)';

% Configuración de la Ventana Gráfica
figure('Name', 'Espectrograma STFT + Detector de Notas - ESP32-S3', 'Color', 'w', 'Position', [100, 100, 1000, 550]);

frequencies = (0:numBins-1) * (fs / N);
timeAxis = (0:numFrames-1) * (H / fs);

% Crear imagen del espectrograma
hImage = imagesc(timeAxis, frequencies, specMatrix);
axis xy; 
colormap(jet); 
colorbar;
caxis([-90 -20]); 

xlabel('Tiempo (s)', 'FontSize', 11, 'FontWeight', 'bold');
ylabel('Frecuencia (Hz)', 'FontSize', 11, 'FontWeight', 'bold');
hTitle = title('Espectrograma STFT | Tono: -- Hz (Silencio / Sin nota)', 'FontSize', 12, 'FontWeight', 'bold');

disp('Aplicación de Detección de Notas activa. Emite un tono o silba...');
flush(s, "input");

expectedLength = N + numBins; 
audioBuffer = zeros(1, N);    

% Nombres de notas musicales estándar
noteNames = {'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'};

try
    while ishandle(hImage)
        if s.NumBytesAvailable > 0
            lineData = readline(s);
            
            cleanedLine = strtrim(char(lineData));
            if ~isempty(cleanedLine)
                dataValues = str2double(strsplit(cleanedLine, ','));
                dataValues(isnan(dataValues)) = []; 
                
                if length(dataValues) >= expectedLength
                    newBlock = dataValues(1:N);
                    newBlock = newBlock(:)'; 
                    
                    % Actualizar buffer deslizante con hop size H
                    audioBuffer = [audioBuffer(H+1:end), newBlock(1:H)];
                    frame = audioBuffer; 
                    
                    % --- PROCESAMIENTO STFT ---
                    windowedFrame = frame .* windowHann;
                    fftRes = fft(windowedFrame);
                    mag_raw = abs(fftRes(1:numBins)) * (2 / sum(windowHann)); 
                    mag_dB = 20 * log10(mag_raw + 1e-6);
                    
                    % --- APLICACIÓN: DETECCIÓN DE TONO Y NOTA MUSICAL ---
                    [maxVal, maxIdx] = max(mag_dB);
                    peakFreq = frequencies(maxIdx);
                    
                    % Umbral de energía para ignorar el ruido de fondo (-50 dB)
                    if maxVal > -50 && peakFreq > 50
                        % Fórmula MIDI para conversión de frecuencia a nota
                        midiNote = round(69 + 12 * log2(peakFreq / 440));
                        noteIndex = mod(midiNote, 12) + 1;
                        octave = floor(midiNote / 12) - 1;
                        detectedNote = noteNames{noteIndex};
                        
                        titleStr = sprintf('Espectrograma STFT | Tono: %.1f Hz -> Nota: %s%d (Mag: %.1f dB)', ...
                            peakFreq, detectedNote, octave, maxVal);
                    else
                        titleStr = 'Espectrograma STFT | Analizando audio (Silencio detectado)';
                    end
                    
                    % Desplazar matriz del espectrograma a la izquierda (scroll)
                    specMatrix = [specMatrix(:, 2:end), mag_dB(:)];
                    
                    % Actualizar gráfico y título en tiempo real
                    set(hImage, 'CData', specMatrix);
                    set(hTitle, 'String', titleStr);
                    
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
