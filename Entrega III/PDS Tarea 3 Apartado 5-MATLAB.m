#include <Arduino.h>
#include "driver/i2s.h"
#include "esp_timer.h"
#include "esp_dsp.h"
#include <math.h>

// ==========================================
// CONFIGURACIÓN DE PINES HARDWARE
// ==========================================
#define I2S_MIC_PORT      I2S_NUM_0
#define I2S_MIC_SCK       4
#define I2S_MIC_WS        5
#define I2S_MIC_SD        6

#define I2S_SPK_PORT      I2S_NUM_1
#define I2S_SPK_BCLK      15
#define I2S_SPK_LRC       16
#define I2S_SPK_DIN       17

// ==========================================
// PARÁMETROS DSP (Fs = 16 kHz, N = 256)
// ==========================================
#define SAMPLE_RATE       16000
#define N_SAMPLES         256     // Tamaño de bloque DMA y puntos de FFT (df = 62.5 Hz)

int32_t micBuffer[N_SAMPLES];
int16_t spkBuffer[N_SAMPLES];

// Buffers alineados para FFT (esp-dsp)
__attribute__((aligned(16))) float fft_input[N_SAMPLES * 2];
__attribute__((aligned(16))) float wind[N_SAMPLES];
float mag_spectrum[N_SAMPLES / 2];

// Modos: 0 = Bypass, 1 = FIR (M=32), 2 = IIR Butterworth (N=4)
int filterMode = 0;
bool printSpectrum = false;

// ==========================================
// 1. FILTRO FIR (Orden M = 32 -> 33 coeficientes)
// Ventana Hamming, Fs = 16 kHz, fc = 1500 Hz
// ==========================================
#define FIR_TAPS 33
const float h_fir[33] = {
  0.000000f, 0.001046f, 0.002412f, 0.003776f, 0.004021f, 0.001603f, 
  -0.004426f, -0.013218f, -0.021449f, -0.023769f, -0.014512f, 0.009864f, 
  0.048605f, 0.095832f, 0.141648f, 0.174979f, 0.187178f, 0.174979f, 
  0.141648f, 0.095832f, 0.048605f, 0.009864f, -0.014512f, -0.023769f, 
  -0.021449f, -0.013218f, -0.004426f, 0.001603f, 0.004021f, 0.003776f, 
  0.002412f, 0.001046f, 0.000000f
};

float firState[FIR_TAPS] = {0.0f};
int firIdx = 0;

inline float processFIR(float x) {
  firState[firIdx] = x;
  float y = 0.0f;
  int idx = firIdx;
  for (int k = 0; k < FIR_TAPS; k++) {
    y += h_fir[k] * firState[idx];
    if (--idx < 0) idx = FIR_TAPS - 1;
  }
  if (++firIdx >= FIR_TAPS) firIdx = 0;
  return y;
}

// ==========================================
// 2. FILTRO IIR BUTTERWORTH (Orden N = 4 -> 2 Biquads SOS)
// Transformada Bilineal, Fs = 16 kHz, fc = 1500 Hz
// ==========================================
typedef struct {
  float b0, b1, b2, a1, a2;
  float z1, z2;
} Biquad;

Biquad sos[2] = {
  { 0.06949090f, 0.13898181f, 0.06949090f, -1.37137466f, 0.64933827f, 0.0f, 0.0f },
  { 0.05568381f, 0.11136762f, 0.05568381f, -1.09889727f, 0.32163251f, 0.0f, 0.0f }
};

inline float processIIR(float x) {
  float y = x;
  for (int s = 0; s < 2; s++) {
    float out = sos[s].b0 * y + sos[s].z1;
    sos[s].z1 = sos[s].b1 * y - sos[s].a1 * out + sos[s].z2;
    sos[s].z2 = sos[s].b2 * y - sos[s].a2 * out;
    y = out;
  }
  return y;
}

// ==========================================
// CONFIGURACIÓN I2S Y DSP
// ==========================================
void setupI2S() {
  i2s_config_t mic_cfg = {
    .mode = (i2s_mode_t)(I2S_MODE_MASTER | I2S_MODE_RX),
    .sample_rate = SAMPLE_RATE,
    .bits_per_sample = I2S_BITS_PER_SAMPLE_32BIT,
    .channel_format = I2S_CHANNEL_FMT_ONLY_LEFT,
    .communication_format = I2S_COMM_FORMAT_STAND_I2S,
    .intr_alloc_flags = ESP_INTR_FLAG_LEVEL1,
    .dma_buf_count = 4,
    .dma_buf_len = N_SAMPLES,
    .use_apll = false
  };
  i2s_pin_config_t mic_pins = {
    .bck_io_num = I2S_MIC_SCK, .ws_io_num = I2S_MIC_WS,
    .data_out_num = I2S_PIN_NO_CHANGE, .data_in_num = I2S_MIC_SD
  };
  i2s_driver_install(I2S_MIC_PORT, &mic_cfg, 0, NULL);
  i2s_set_pin(I2S_MIC_PORT, &mic_pins);

  i2s_config_t spk_cfg = {
    .mode = (i2s_mode_t)(I2S_MODE_MASTER | I2S_MODE_TX),
    .sample_rate = SAMPLE_RATE,
    .bits_per_sample = I2S_BITS_PER_SAMPLE_16BIT,
    .channel_format = I2S_CHANNEL_FMT_ONLY_LEFT,
    .communication_format = I2S_COMM_FORMAT_STAND_I2S,
    .intr_alloc_flags = ESP_INTR_FLAG_LEVEL1,
    .dma_buf_count = 4,
    .dma_buf_len = N_SAMPLES,
    .use_apll = false,
    .tx_desc_auto_clear = true
  };
  i2s_pin_config_t spk_pins = {
    .bck_io_num = I2S_SPK_BCLK, .ws_io_num = I2S_SPK_LRC,
    .data_out_num = I2S_SPK_DIN, .data_in_num = I2S_PIN_NO_CHANGE
  };
  i2s_driver_install(I2S_SPK_PORT, &spk_cfg, 0, NULL);
  i2s_set_pin(I2S_SPK_PORT, &spk_pins);
}

void setup() {
  Serial.begin(115200);
  setupI2S();

  // Inicializar tablas FFT de esp-dsp y ventana de Hann
  dsps_fft2r_init_fc32(NULL, CONFIG_DSP_MAX_FFT_SIZE);
  dsps_wind_hann_f32(wind, N_SAMPLES);

  Serial.println("=== SISTEMA INTEGRADO DSP (ETAPA 3) ===");
  Serial.println("Comandos: '0'=Bypass | '1'=FIR | '2'=IIR | 't'=Medir CPU | 's'=Toggle Espectro");
}

void loop() {
  bool measureTime = false;

  if (Serial.available()) {
    char c = Serial.read();
    if (c == '0') { filterMode = 0; Serial.println("Modo: BYPASS"); }
    if (c == '1') { filterMode = 1; Serial.println("Modo: FIR (Orden 32)"); }
    if (c == '2') { filterMode = 2; Serial.println("Modo: IIR Butterworth (Orden 4)"); }
    if (c == 't') { measureTime = true; }
    if (c == 's') { printSpectrum = !printSpectrum; }
  }

  size_t bytesRead = 0, bytesWritten = 0;

  // 1. CAPTURA (I2S RX)
  i2s_read(I2S_MIC_PORT, &micBuffer, sizeof(micBuffer), &bytesRead, portMAX_DELAY);
  int samples = bytesRead / sizeof(int32_t);

  int64_t t0 = esp_timer_get_time();

  // 2. FILTRADO EN TIEMPO REAL (FIR o IIR)
  for (int i = 0; i < samples; i++) {
    float x = (float)(micBuffer[i] >> 15);
    float y = x;

    if (filterMode == 1)      y = processFIR(x);
    else if (filterMode == 2) y = processIIR(x);

    // Preparar entrada compleja para FFT (señal ya filtrada * ventana Hann)
    fft_input[i * 2 + 0] = y * wind[i];
    fft_input[i * 2 + 1] = 0.0f;

    // Saturación para DAC 16 bits
    if (y > 32767.0f)  y = 32767.0f;
    if (y < -32768.0f) y = -32768.0f;
    spkBuffer[i] = (int16_t)y;
  }

  int64_t t1 = esp_timer_get_time();

  // 3. ANÁLISIS ESPECTRAL (FFT esp-dsp sobre señal filtrada)
  dsps_fft2r_fc32(fft_input, N_SAMPLES);
  dsps_bit_rev_fc32(fft_input, N_SAMPLES);

  float peakMag = 0.0f;
  int peakBin = 0;
  for (int k = 1; k < N_SAMPLES / 2; k++) {
    float re = fft_input[k * 2 + 0];
    float im = fft_input[k * 2 + 1];
    mag_spectrum[k] = sqrtf(re * re + im * im) / N_SAMPLES;
    if (mag_spectrum[k] > peakMag) {
      peakMag = mag_spectrum[k];
      peakBin = k;
    }
  }

  int64_t t2 = esp_timer_get_time();

  // Reporte de tiempos para Tabla Comparativa (Tarea 5)
  if (measureTime) {
    float t_filter_us = (float)(t1 - t0);
    float t_fft_us    = (float)(t2 - t1);
    float budget_us   = (samples * 1000000.0f) / SAMPLE_RATE; // 16000 us
    Serial.printf("Modo %d | Filtro: %.1f us | FFT: %.1f us | Carga Total: %.2f%% | Pico: %.1f Hz\n",
                  filterMode, t_filter_us, t_fft_us,
                  ((t_filter_us + t_fft_us) / budget_us) * 100.0f,
                  peakBin * ((float)SAMPLE_RATE / N_SAMPLES));
  }

  // Salida para Serial Plotter (Espectro en vivo post-filtrado)
  if (printSpectrum) {
    for (int k = 0; k < N_SAMPLES / 2; k++) {
      Serial.println(mag_spectrum[k]);
    }
  }

  // 4. SALIDA (I2S TX)
  i2s_write(I2S_SPK_PORT, &spkBuffer, samples * sizeof(int16_t), &bytesWritten, portMAX_DELAY);
}
