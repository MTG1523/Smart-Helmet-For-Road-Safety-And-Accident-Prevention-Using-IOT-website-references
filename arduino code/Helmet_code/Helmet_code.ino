/**
 * SMART HELMET - HELMET UNIT (FINAL ANALOG VERSION)
 * Hardware: ESP32 (38-Pin) | Core: ESP32 Arduino 3.3.x
 * Sensors: MPU6050 (Crash), MQ-3 (Alcohol - Analog), IR Sensor (Head)
 */

#include <esp_now.h>
#include <WiFi.h>
#include <Wire.h>
#include <math.h>

// --- 1. PIN DEFINITIONS ---
#define PIN_MQ3       34
#define PIN_IR        35

// --- 2. I2C CONFIG ---
#define MPU_ADDR      0x68
#define I2C_SDA       21
#define I2C_SCL       22

// --- 3. SENSITIVITY SETTINGS ---
#define ALCOHOL_LIMIT   500   // remapped scale (0-1000)
#define CRASH_THRESHOLD 12000

// --- 4. DATA PACKET STRUCTURE (must match Bike Unit) ---
typedef struct struct_message {
  bool  isHelmetWorn;
  bool  crashDetected;
  bool  alcoholDetected;
  int   alcoholLevel;   // remapped 0-1000
  int   tiltAngle;      // 0-90 degrees
  float acceleration;   // raw MPU magnitude
} struct_message;

struct_message myData;

// --- 5. ESP-NOW CONFIG ---
uint8_t broadcastAddress[] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
esp_now_peer_info_t peerInfo;

// ESP32 Arduino Core 3.3.x (ESP-IDF 5.5+) send callback
void OnDataSent(const wifi_tx_info_t *tx_info, esp_now_send_status_t status) {
  (void)tx_info;
  (void)status;
}

void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println("\nHelmet Unit Starting...");

  // 1. Sensor Pins
  pinMode(PIN_MQ3, INPUT);
  pinMode(PIN_IR, INPUT);

  // 2. I2C
  Wire.begin(I2C_SDA, I2C_SCL);
  Wire.setClock(100000);

  // 3. Wake up MPU6050
  Wire.beginTransmission(MPU_ADDR);
  Wire.write((uint8_t)0x6B);
  Wire.write((uint8_t)0x00);
  byte error = Wire.endTransmission();

  if (error == 0) {
    Serial.println("MPU6050 Found & Ready!");
    // Set accelerometer range to +/- 8G (1g = 4096 LSB)
    Wire.beginTransmission(MPU_ADDR);
    Wire.write((uint8_t)0x1C);
    Wire.write((uint8_t)0x10);
    Wire.endTransmission();
  } else {
    Serial.print("MPU Error: ");
    Serial.println(error);
    while (1) {
      delay(100);
    }
  }

  // 4. WiFi + ESP-NOW
  WiFi.mode(WIFI_STA);
  Serial.print("Helmet MAC: ");
  Serial.println(WiFi.macAddress());

  if (esp_now_init() != ESP_OK) {
    Serial.println("ESP-NOW init failed");
    return;
  }

  esp_now_register_send_cb(OnDataSent);

  memset(&peerInfo, 0, sizeof(peerInfo));
  memcpy(peerInfo.peer_addr, broadcastAddress, 6);
  peerInfo.channel = 0;
  peerInfo.encrypt = false;

  if (esp_now_add_peer(&peerInfo) != ESP_OK) {
    Serial.println("Failed to add peer");
    return;
  }

  Serial.println("System Ready!");
}

void loop() {
  // --- 1. HELMET WORN ---
  myData.isHelmetWorn = (digitalRead(PIN_IR) == LOW);

  // --- 2. ALCOHOL SENSOR ---
  int rawAlcohol = analogRead(PIN_MQ3);
  myData.alcoholLevel    = map(rawAlcohol, 0, 4095, 0, 1000); // remap to 0-1000
  myData.alcoholDetected = (myData.alcoholLevel > ALCOHOL_LIMIT);

  // --- 3. MPU6050 ---
  long magnitude = 0;
  float roll = 0.0f;

  Wire.beginTransmission(MPU_ADDR);
  Wire.write((uint8_t)0x3B);
  if (Wire.endTransmission(false) == 0 &&
      Wire.requestFrom((uint8_t)MPU_ADDR, (uint8_t)6, true) == 6) {
    uint8_t axH = Wire.read(), axL = Wire.read();
    uint8_t ayH = Wire.read(), ayL = Wire.read();
    uint8_t azH = Wire.read(), azL = Wire.read();

    int16_t AcX = (int16_t)((axH << 8) | axL);
    int16_t AcY = (int16_t)((ayH << 8) | ayL);
    int16_t AcZ = (int16_t)((azH << 8) | azL);

    magnitude = (long)sqrt((double)AcX * AcX + (double)AcY * AcY + (double)AcZ * AcZ);
    roll = atan2((double)abs(AcY), (double)abs(AcZ)) * 180.0 / PI;
  } else {
    Serial.println("MPU6050 read failed");
  }

  // --- TILT ANGLE (0-90 degrees) ---
  myData.tiltAngle    = (int)constrain((long)roll, 0, 90);
  myData.acceleration = (float)magnitude;

  // --- CRASH LOGIC (No head = no crash) ---
  if (magnitude > CRASH_THRESHOLD && myData.isHelmetWorn) {
    myData.crashDetected = true;
    Serial.print("CRASH! Mag: ");
    Serial.println(magnitude);
  } else {
    myData.crashDetected = false;
  }

  // --- DEBUG ---
  Serial.print("Head: ");   Serial.print(myData.isHelmetWorn);
  Serial.print(" | Alc: "); Serial.print(myData.alcoholLevel);
  Serial.print(" | Tilt: "); Serial.print(myData.tiltAngle);
  Serial.print(" | Accel: "); Serial.println(magnitude);

  // --- SEND IMMEDIATELY ---
  esp_now_send(broadcastAddress, (uint8_t *)&myData, sizeof(myData));

  delay(myData.crashDetected ? 300 : 100);
}