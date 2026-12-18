/*
 * Smart Shoe — mock BLE sender (ESP32)
 *
 * Simulates a walking gait cycle and notifies (x, y, z) over BLE at 20 Hz,
 * matching the Flutter app's MockShoeService.
 *
 * Board:   Seeed Studio XIAO ESP32S3 (any ESP32 with BLE also works)
 *          Tools > Board > esp32 > "XIAO_ESP32S3"
 *          Tools > USB CDC On Boot > "Enabled"  (needed for Serial output)
 *          Attach the U.FL antenna that came with the board for usable range.
 * Library: "BLE" that ships with the ESP32 Arduino core (no extra install)
 *
 * The user LED (GPIO21) is on while a phone is connected.
 *
 * Packet (12 bytes, little-endian), sent as a notification:
 *   bytes 0-3   float32  x   (0..100, inner -> outer edge of foot)
 *   bytes 4-7   float32  y   (0..100, toes -> heel)
 *   bytes 8-11  float32  z   (0..1023, pressure)
 */

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

#define DEVICE_NAME          "SmartShoe"
#define SERVICE_UUID         "4ba67ac2-d9f9-4526-9d3d-2c161c4b70fa"
#define DATA_CHAR_UUID       "3ee44b7e-9447-4d89-8ffb-ab1b0862ffe6"

#define STATUS_LED_PIN       21     // XIAO ESP32S3 user LED, active LOW

const uint32_t SAMPLE_INTERVAL_MS = 50;   // 20 Hz
const uint32_t STANCE_MS = 1000;          // foot on the ground
const uint32_t SWING_MS  = 600;           // foot in the air (z = 0)

// Stance-phase keyframes: phase (0..1), x, y, z — same as the app's mock.
const int KEYFRAME_COUNT = 7;
const float KEYFRAMES[KEYFRAME_COUNT][4] = {
  {0.00f, 38,  94,  150},  // heel strike
  {0.15f, 37,  88,  900},  // heel peak
  {0.35f, 58,  62,  450},  // midfoot (outer edge)
  {0.55f, 50,  40,  600},
  {0.75f, 45,  28,  980},  // ball of foot peak
  {0.90f, 24,  10,  720},  // big toe push-off
  {1.00f, 22,   6,   40},
};

BLECharacteristic *dataChar = nullptr;
bool deviceConnected = false;
bool wasConnected = false;
uint32_t streamStartMs = 0;
uint32_t lastSampleMs = 0;

class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer *server) override {
    deviceConnected = true;
    streamStartMs = millis();
    Serial.println("Client connected");
  }
  void onDisconnect(BLEServer *server) override {
    deviceConnected = false;
    Serial.println("Client disconnected");
  }
};

float noise(float amplitude) {
  return (random(-1000, 1001) / 1000.0f) * amplitude;
}

float smoothstep(float t) {
  return t * t * (3 - 2 * t);
}

void interpolate(float phase, float &x, float &y, float &z) {
  for (int i = 0; i < KEYFRAME_COUNT - 1; i++) {
    const float *a = KEYFRAMES[i];
    const float *b = KEYFRAMES[i + 1];
    if (phase <= b[0]) {
      float s = smoothstep((phase - a[0]) / (b[0] - a[0]));
      x = a[1] + (b[1] - a[1]) * s;
      y = a[2] + (b[2] - a[2]) * s;
      z = a[3] + (b[3] - a[3]) * s;
      return;
    }
  }
  const float *last = KEYFRAMES[KEYFRAME_COUNT - 1];
  x = last[1];
  y = last[2];
  z = last[3];
}

void sendSample() {
  uint32_t t = (millis() - streamStartMs) % (STANCE_MS + SWING_MS);
  float x, y, z;

  if (t < STANCE_MS) {
    interpolate((float)t / STANCE_MS, x, y, z);
    x += noise(1.2f);
    y += noise(1.2f);
    z += noise(25.0f);
  } else {
    const float *last = KEYFRAMES[KEYFRAME_COUNT - 1];
    x = last[1];
    y = last[2];
    z = 0;
  }

  x = constrain(x, 0.0f, 100.0f);
  y = constrain(y, 0.0f, 100.0f);
  z = constrain(z, 0.0f, 1023.0f);

  uint8_t packet[12];
  memcpy(packet + 0, &x, 4);   // ESP32 is little-endian
  memcpy(packet + 4, &y, 4);
  memcpy(packet + 8, &z, 4);

  dataChar->setValue(packet, sizeof(packet));
  dataChar->notify();

  // Serial.printf("x=%.1f y=%.1f z=%.1f\n", x, y, z);
}

void setup() {
  Serial.begin(115200);
  randomSeed(esp_random());

  pinMode(STATUS_LED_PIN, OUTPUT);
  digitalWrite(STATUS_LED_PIN, HIGH);  // off

  BLEDevice::init(DEVICE_NAME);
  BLEServer *server = BLEDevice::createServer();
  server->setCallbacks(new ServerCallbacks());

  BLEService *service = server->createService(SERVICE_UUID);
  dataChar = service->createCharacteristic(
      DATA_CHAR_UUID,
      BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  dataChar->addDescriptor(new BLE2902());  // lets the app enable notifications
  service->start();

  BLEAdvertising *advertising = BLEDevice::getAdvertising();
  advertising->addServiceUUID(SERVICE_UUID);
  advertising->setScanResponse(true);
  BLEDevice::startAdvertising();

  Serial.println("Advertising as \"" DEVICE_NAME "\"");
}

void loop() {
  uint32_t now = millis();

  if (deviceConnected && now - lastSampleMs >= SAMPLE_INTERVAL_MS) {
    lastSampleMs = now;
    sendSample();
  }

  // Restart advertising after a disconnect so the app can reconnect.
  if (!deviceConnected && wasConnected) {
    delay(300);
    BLEDevice::startAdvertising();
    Serial.println("Advertising again");
  }
  wasConnected = deviceConnected;

  digitalWrite(STATUS_LED_PIN, deviceConnected ? LOW : HIGH);
}
