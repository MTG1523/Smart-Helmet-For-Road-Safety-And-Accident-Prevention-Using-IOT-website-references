/**
 * SMART HELMET - HELMET UNIT (FINAL ANALOG VERSION)
 * Hardware: ESP32 (38-Pin)
 * Sensors: MPU6050 (Crash), MQ-3 (Alcohol - Analog), IR Sensor (Head)
 */

#include <esp_now.h>
#include <WiFi.h>
#include <Wire.h>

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

// --- 4. DATA PACKET STRUCTURE ---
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

void OnDataSent(const uint8_t *mac_addr, esp_now_send_status_t status) {}

void setup() {
  Serial.begin(115200);
  while (!Serial) delay(10);
  Serial.println("Helmet Unit Starting...");

  // 1. Sensor Pins
  pinMode(PIN_MQ3, INPUT);
  pinMode(PIN_IR, INPUT);

  // 2. I2C
  Wire.begin(I2C_SDA, I2C_SCL);
  Wire.setClock(100000);

  // 3. Wake up MPU6050
  Wire.beginTransmission(MPU_ADDR);
  Wire.write(0x6B);
  Wire.write(0);
  byte error = Wire.endTransmission();

  if (error == 0) {
    Serial.println("MPU6050 Found & Ready!");
    // Set Range to +/- 8G
    Wire.beginTransmission(MPU_ADDR);
    Wire.write(0x1C);
    Wire.write(0x10);
    Wire.endTransmission();
  } else {
    Serial.print("MPU Error: "); Serial.println(error);
    while(1);
  }

  // 4. WiFi + ESP-NOW
  WiFi.mode(WIFI_STA);
  if (esp_now_init() != ESP_OK) { Serial.println("ESP-NOW init failed"); return; }

  esp_now_register_send_cb(OnDataSent);
  memcpy(peerInfo.peer_addr, broadcastAddress, 6);
  peerInfo.channel = 0;
  peerInfo.encrypt = false;

  if (esp_now_add_peer(&peerInfo) != ESP_OK) { Serial.println("Failed to add peer"); return; }

  Serial.println("System Ready!");
}

void loop() {
  // --- 1. HELMET WORN ---
  myData.isHelmetWorn = (digitalRead(PIN_IR) == LOW);

  // --- 2. ALCOHOL SENSOR ---
  int rawAlcohol = analogRead(PIN_MQ3);
  myData.alcoholLevel   = map(rawAlcohol, 0, 4095, 0, 1000); // remap to 0-1000
  myData.alcoholDetected = (myData.alcoholLevel > ALCOHOL_LIMIT);

  // --- 3. MPU6050 ---
  Wire.beginTransmission(MPU_ADDR);
  Wire.write(0x3B);
  Wire.endTransmission(false);
  Wire.requestFrom(MPU_ADDR, 6, true);

  int16_t AcX = Wire.read() << 8 | Wire.read();
  int16_t AcY = Wire.read() << 8 | Wire.read();
  int16_t AcZ = Wire.read() << 8 | Wire.read();

  long magnitude = sqrt(pow(AcX, 2) + pow(AcY, 2) + pow(AcZ, 2));

  // --- TILT ANGLE (0-90 degrees) ---
  float roll = atan2(abs(AcY), abs(AcZ)) * 180.0 / PI;
  myData.tiltAngle   = (int)constrain(roll, 0, 90);
  myData.acceleration = (float)magnitude;

  // --- CRASH LOGIC ---
  if (magnitude > CRASH_THRESHOLD) {
    myData.crashDetected = true;
    Serial.print("CRASH! Mag: "); Serial.println(magnitude);
    delay(200);
  } else {
    myData.crashDetected = false;
  }

  // Safety: no head = no crash
  if (!myData.isHelmetWorn) myData.crashDetected = false;

  // --- DEBUG ---
  Serial.print("Head: ");  Serial.print(myData.isHelmetWorn);
  Serial.print(" | Alc: "); Serial.print(myData.alcoholLevel);
  Serial.print(" | Tilt: "); Serial.print(myData.tiltAngle);
  Serial.print(" | Accel: "); Serial.println(magnitude);

  // --- SEND ---
  esp_now_send(broadcastAddress, (uint8_t *)&myData, sizeof(myData));

  delay(100);
}