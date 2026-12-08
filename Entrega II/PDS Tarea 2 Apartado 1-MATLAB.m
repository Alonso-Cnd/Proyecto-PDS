% Configuración del Puerto Serial
portName = 'COM3'; % Cambia por tu puerto correspondiente
baudRate = 500000;

% Limpiar conexiones previas
existingPorts = instrfind;
if ~isempty(existingPorts)
    delete(existingPorts);
end

s = serialport(portName, baudRate);
configureTerminator(s, "LF");

% Parámetros de la FFT
N = 256;
numBins = N / 2;
fs = 16000; 
frequencies = (0:numBins-1) * (fs / N);

% Configuración de la Ventana Gráfica en Paralelo (Subplots)
figure('Name', 'Validación y Visualización Paralela FFT - ESP32 vs MATLAB', 'Color', 'w', 'Position', [100, 100, 900, 600]);

% Gráfica Superior: FFT en ESP32-S3
subplot(2,1,1);
hPlotESP = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0 0.447 0.741]);
grid on;
xlabel('Frecuencia (Hz)', 'FontSize', 10);
ylabel('Magnitud', 'FontSize', 10);
title('1. FFT en Tiempo Real (Calculada en ESP32-S3 con esp-dsp)', 'FontSize', 11, 'FontWeight', 'bold');
axis([0 fs/2 0 15]);

% Gráfica Inferior: FFT de Referencia en MATLAB
subplot(2,1,2);
hPlotMATLAB = plot(frequencies, zeros(1, numBins), 'LineWidth', 1.5, 'Color', [0.85 0.325 0.098]);
grid on;
xlabel('Frecuencia (Hz)', 'FontSize', 10);
ylabel('Magnitud', 'FontSize', 10);
title('2. FFT de Referencia (Calculada en MATLAB para Validación)', 'FontSize', 11, 'FontWeight', 'bold');
axis([0 fs/2 0 15]);

disp('Conectado. Generando gráficas paralelas en tiempo real...');
flush(s, "input");

try
    while ishandle(hPlotESP)
        if s.NumBytesAvailable > 0
            lineData = readline(s);
            dataValues = str2num(lineData); %#ok<ST2NM>
            
            % El tamaño total esperado es N (tiempo) + numBins (magnitud ESP32) = 384 elementos
            expectedLength = N + numBins;
            
            if length(dataValues) == expectedLength
                % Separar los datos recibidos
                timeBlock = dataValues(1:N);
                magESP = dataValues(N+1:end);
                
                % --- REFERENCIA MATLAB ---
                % Aplicar ventana de Hann y calcular FFT nativa de referencia
                windowMatlab = hann(N)';
                windowedTime = timeBlock .* windowMatlab;
                fftRef = fft(windowedTime);
                magMatlab = abs(fftRef(1:numBins));
                
                % Actualizar ambas gráficas en paralelo
                set(hPlotESP, 'YData', magESP);
                set(hPlotMATLAB, 'YData', magMatlab);
                drawnow limitrate;
            end
        end
    end
catch ME
    disp(['Detenido: ', ME.message]);
end

clear s;
disp('Puerto serial cerrado.');
