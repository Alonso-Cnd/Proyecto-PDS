#include <Arduino.h>
#include <driver/i2s.h>
#include "esp_dsp.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/queue.h"

// CONFIGURACIÓN DE PINES Y PARÁMETROS
#define SAMPLE_RATE     16000     
#define BLOCK_SIZE      256       // Debe ser potencia de 2

// Micrófono INMP441 (I2S RX)
#define MIC_I2S_PORT    I2S_NUM_0
#define MIC_I2S_SD      GPIO_NUM_4
#define MIC_I2S_WS      GPIO_NUM_5
#define MIC_I2S_SCK     GPIO_NUM_6

// Amplificador MAX98357A (I2S TX)
#define AMP_I2S_PORT    I2S_NUM_1
#define AMP_I2S_DIN     GPIO_NUM_15
#define AMP_I2S_LRC     GPIO_NUM_16
#define AMP_I2S_BCLK    GPIO_NUM_17

// ESTRUCTURA DE DATOS PARA LA COLA DE FREERTOS
struct AudioPacket {
    float time_block[BLOCK_SIZE];
    float mag_block[BLOCK_SIZE / 2];
};

QueueHandle_t serialQueue;

// BUFFERS PARA AUDIO Y FFT
int32_t raw_samples[BLOCK_SIZE];
int16_t out_samples[BLOCK_SIZE * 2]; 

__attribute__((aligned(16))) float fft_buff[BLOCK_SIZE * 2];
float window[BLOCK_SIZE]; 

// --- TAREA FREERTOS PARA EL ENVÍO SERIAL (Corre en Core 0) ---
void serialTask(void *pvParameters) {
    AudioPacket pkt;
    while (true) {
        // Espera bloqueante eficiente hasta que haya datos en la cola
        if (xQueueReceive(serialQueue, &pkt, portMAX_DELAY) == pdPASS) {
            
            // 1. Enviar muestras de tiempo
            for (int i = 0; i < BLOCK_SIZE; i++) {
                Serial.print(pkt.time_block[i], 4);
                Serial.print(",");
            }

            // 2. Enviar bins de magnitud de la FFT
            for (int i = 0; i < BLOCK_SIZE / 2; i++) {
                Serial.print(pkt.mag_block[i], 4);
                if (i < (BLOCK_SIZE / 2) - 1) {
                    Serial.print(",");
                }
            }
            Serial.println(); // Fin de trama para MATLAB
        }
    }
}

void initMicI2S() {
  i2s_config_t i2s_config = {
    .mode = (i2s_mode_t)(I2S_MODE_MASTER | I2S_MODE_RX),
    .sample_rate = SAMPLE_RATE,
    .bits_per_sample = I2S_BITS_PER_SAMPLE_32BIT,
    .channel_format = I2S_CHANNEL_FMT_ONLY_LEFT,
    .communication_format = i2s_comm_format_t(I2S_COMM_FORMAT_STAND_I2S),
    .intr_alloc_flags = ESP_INTR_FLAG_LEVEL1,
    .dma_buf_count = 4,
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
    .bits_per_sample = I2S_BITS_PER_SAMPLE_16BIT,
    .channel_format = I2S_CHANNEL_FMT_RIGHT_LEFT,
    .communication_format = i2s_comm_format_t(I2S_COMM_FORMAT_STAND_I2S),
    .intr_alloc_flags = ESP_INTR_FLAG_LEVEL1,
    .dma_buf_count = 4,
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

void setup() {
  Serial.begin(500000); 
  delay(1000);

  // Inicializar tablas de la FFT en esp-dsp
  if (dsps_fft4r_init_fc32(NULL, BLOCK_SIZE) != ESP_OK) {
    Serial.println("Error al inicializar tablas FFT!");
  }

  // Generar ventana de Hann
  dsps_wind_hann_f32(window, BLOCK_SIZE);

  initMicI2S();
  initAmpI2S();

  // Crear la cola de mensajes (capacidad para 2 paquetes en espera)
  serialQueue = xQueueCreate(2, sizeof(AudioPacket));

  // Crear la tarea en FreeRTOS y asignarla específicamente al Core 0
  xTaskCreatePinnedToCore(
      serialTask,   /* Función de la tarea */
      "SerialTask", /* Nombre descriptivo */
      4096,         /* Tamaño de la pila (Stack en bytes) */
      NULL,         /* Parámetros de entrada */
      1,            /* Prioridad de la tarea */
      NULL,         /* Handle de la tarea */
      0             /* Núcleo asignado (Core 0) */
  );
}

void loop() {
  size_t bytes_read = 0;
  size_t bytes_written = 0;

  // Lectura ultrarrápida del micrófono en Core 1
  esp_err_t result = i2s_read(MIC_I2S_PORT, &raw_samples, sizeof(raw_samples), &bytes_read, 100);

  if (result == ESP_OK && bytes_read > 0) {
    int samples_read = bytes_read / sizeof(int32_t);
    AudioPacket currentPacket;

    for (int i = 0; i < samples_read; i++) {
      int32_t val = raw_samples[i] >> 17;
      val = (int32_t)(val * 0.7);
      if (val > 32767)  val = 32767;
      if (val < -32768) val = -32768;

      int16_t sample_16 = (int16_t)val;
      out_samples[i * 2]     = sample_16; 
      out_samples[i * 2 + 1] = sample_16; 

      currentPacket.time_block[i] = (float)val / 32768.0f;
      fft_buff[i * 2]     = currentPacket.time_block[i] * window[i];
      fft_buff[i * 2 + 1] = 0.0f; 
    }

    // Ejecutar FFT optimizada en hardware
    dsps_fft4r_fc32(fft_buff, BLOCK_SIZE);
    dsps_bit_rev_fc32(fft_buff, BLOCK_SIZE);

    // Calcular magnitudes y guardarlas en el paquete
    for (int i = 0; i < BLOCK_SIZE / 2; i++) {
      float real = fft_buff[i * 2];
      float imag = fft_buff[i * 2 + 1];
      currentPacket.mag_block[i] = sqrtf(real * real + imag * imag);
    }

    // Enviar a la cola de FreeRTOS de forma NO bloqueante (timeout = 0)
    // Si el puerto serial está ocupado, descarta el frame actual pero jamás detiene el audio.
    xQueueSendToBack(serialQueue, &currentPacket, 0);

    // Reproducción inmediata del audio por el parlante (Loopback sin interrupciones)
    i2s_write(AMP_I2S_PORT, &out_samples, samples_read * 2 * sizeof(int16_t), &bytes_written, 100);
  }
}
