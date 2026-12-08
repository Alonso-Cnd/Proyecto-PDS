#include <Arduino.h>
#include <driver/i2s.h>

// ==========================================
// CONFIGURACIÓN DE PINES Y PARÁMETROS DE AUDIO
// ==========================================
#define SAMPLE_RATE     16000     // Frecuencia de muestreo (16 kHz, voz estándar / Nyquist = 8 kHz)
#define BLOCK_SIZE      128       // Tamaño de bloque DMA para latencia ultrabaja (~8 ms)

// Micrófono INMP441 (I2S RX - Entrada)
#define MIC_I2S_PORT    I2S_NUM_0
#define MIC_I2S_SD      GPIO_NUM_4
#define MIC_I2S_WS      GPIO_NUM_5
#define MIC_I2S_SCK     GPIO_NUM_6

// Amplificador MAX98357A (I2S TX - Salida)
#define AMP_I2S_PORT    I2S_NUM_1
#define AMP_I2S_DIN     GPIO_NUM_15
#define AMP_I2S_LRC     GPIO_NUM_16
#define AMP_I2S_BCLK    GPIO_NUM_17

// ==========================================
// BUFFERS DE TRABAJO
// ==========================================
int32_t raw_samples[BLOCK_SIZE];
int16_t out_samples[BLOCK_SIZE * 2]; // Salida estéreo (Izquierda + Derecha)

// ==========================================
// INICIALIZACIÓN DE PUERTOS I2S
// ==========================================
void initMicI2S() {
  i2s_config_t i2s_config = {
    .mode = (i2s_mode_t)(I2S_MODE_MASTER | I2S_MODE_RX),
    .sample_rate = SAMPLE_RATE,
    .bits_per_sample = I2S_BITS_PER_SAMPLE_32BIT,         // Captura a 32 bits desde el INMP441
    .channel_format = I2S_CHANNEL_FMT_ONLY_LEFT,
    .communication_format = i2s_comm_format_t(I2S_COMM_FORMAT_STAND_I2S),
    .intr_alloc_flags = ESP_INTR_FLAG_LEVEL1,
    .dma_buf_count = 8,
    .dma_buf_len = BLOCK_SIZE,
    .use_apll = false,
    .tx_desc_auto_clear = false,
    .fixed_mclk = 0
  };

  i2s_pin_config_t pin_config = {
    .bck_io_num = MIC_I2S_SCK,
    .ws_io_num = MIC_I2S_WS,
    .data_out_num = I2S_PIN_NO_CHANGE,
    .data_in_num = MIC_I2S_SD
  };

  i2s_driver_install(MIC_I2S_PORT, &i2s_config, 0, NULL);
  i2s_set_pin(MIC_I2S_PORT, &pin_config);
}

void initAmpI2S() {
  i2s_config_t i2s_config = {
    .mode = (i2s_mode_t)(I2S_MODE_MASTER | I2S_MODE_TX),
    .sample_rate = SAMPLE_RATE,
    .bits_per_sample = I2S_BITS_PER_SAMPLE_16BIT,         // Emisión estándar I2S a 16 bits
    .channel_format = I2S_CHANNEL_FMT_RIGHT_LEFT,
    .communication_format = i2s_comm_format_t(I2S_COMM_FORMAT_STAND_I2S),
    .intr_alloc_flags = ESP_INTR_FLAG_LEVEL1,
    .dma_buf_count = 8,
    .dma_buf_len = BLOCK_SIZE,
    .use_apll = false,
    .tx_desc_auto_clear = true,
    .fixed_mclk = 0
  };

  i2s_pin_config_t pin_config = {
    .bck_io_num = AMP_I2S_BCLK,
    .ws_io_num = AMP_I2S_LRC,
    .data_out_num = AMP_I2S_DIN,
    .data_in_num = I2S_PIN_NO_CHANGE
  };

  i2s_driver_install(AMP_I2S_PORT, &i2s_config, 0, NULL);
  i2s_set_pin(AMP_I2S_PORT, &pin_config);
}

// ==========================================
// SETUP Y LOOP PRINCIPAL
// ==========================================
void setup() {
  Serial.begin(115200);
  delay(1000);

  Serial.println("Inicializando audio en tiempo real (Passthrough/Loopback sin retardo)...");

  // Inicializar periféricos I2S
  initMicI2S();
  initAmpI2S();

  Serial.println("Sistema listo. Transmitiendo voz...");
}

void loop() {
  size_t bytes_read = 0;
  size_t bytes_written = 0;

  // 1. Capturar bloque de muestras desde el micrófono I2S
  esp_err_t result = i2s_read(MIC_I2S_PORT, &raw_samples, sizeof(raw_samples), &bytes_read, 100);

  if (result == ESP_OK && bytes_read > 0) {
    int samples_read = bytes_read / sizeof(int32_t);

    for (int i = 0; i < samples_read; i++) {
      // 2. Escalado de bits (>> 17 ajusta el rango dinámico del INMP441)
      int32_t val = raw_samples[i] >> 17;

      // 3. Ajuste fino de volumen por software (0.65 = 65% para evitar acoples)
      val = (int32_t)(val * 0.65);

      // Limitador de amplitud (clamping) anti-distorsión
      if (val > 32767)  val = 32767;
      if (val < -32768) val = -32768;

      int16_t sample_16 = (int16_t)val;

      // Replicar la muestra en ambos canales para el parlante
      out_samples[i * 2]     = sample_16; // Canal Izquierdo
      out_samples[i * 2 + 1] = sample_16; // Canal Derecho
    }

    // 4. Emitir inmediatamente al amplificador I2S (Lazo cerrado / Loopback)
    i2s_write(AMP_I2S_PORT, &out_samples, samples_read * 2 * sizeof(int16_t), &bytes_written, 100);
  }
}
