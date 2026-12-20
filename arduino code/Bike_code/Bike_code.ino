/**
 * SMART HELMET - BIKE UNIT V2 (App Configurable)
 * Core: ESP32 Arduino 3.3.x
 * Receives ESP-NOW from Helmet -> Controls Relay/Lights/GSM
 * -> Sends live sensor data to Phone App via BLE
 * -> Receives Emergency Number from App via BLE and saves to Flash
 */

#include <esp_now.h>
#include <WiFi.h>
#include <HardwareSerial.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SH110X.h>
#include <TinyGPS++.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <Preferences.h>

// --- PIN DEFINITIONS ---
#define IGNITION_PIN   13
#define LIGHT_GREEN    32
#define LIGHT_YELLOW   14
#define LIGHT_RED      27

// --- RELAY SETTINGS ---
#define RELAY_ON   LOW
#define RELAY_OFF  HIGH
#define RELAY_ONC  HIGH
#define RELAY_OFFC LOW

// --- THRESHOLDS ---
#define LEVEL_DANGER     800
#define LEVEL_YELLOW     500
#define LEVEL_SHOW_VAL   300
#define WARNING_START    5000
#define CUTOFF_TIMEOUT   60000

// --- DEFAULT EMERGENCY CONTACT (Override live via Guardian App over BLE) ---
#define DEFAULT_EMERGENCY_NUMBER "+91XXXXXXXXXX"

// --- BLE CONFIG ---
#define SERVICE_UUID        "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CHARACTERISTIC_UUID "beb5483e-36e1-4688-b7f5-ea07361b26a8" // TX (Sends data to App)
#define CHAR_RX_UUID        "c0de0001-feed-4688-b7f5-ea07361b26a8" // RX (Receives number from App)

BLECharacteristic *pCharacteristic = nullptr;
bool deviceConnected = false;

// --- PREFERENCES (Flash Storage) ---
Preferences preferences;
String emergencyNumber = DEFAULT_EMERGENCY_NUMBER;

// --- BLE SERVER CONNECTION CALLBACKS ---
class MyServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer *pServer) {
    (void)pServer;
    deviceConnected = true;
  }
  void onDisconnect(BLEServer *pServer) {
    (void)pServer;
    deviceConnected = false;
    BLEDevice::startAdvertising();
  }
};

// --- BLE RECEIVE CALLBACK FOR PHONE NUMBER (ESP32 Core 3.x compatible) ---
class MyRxCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *pChar) {
    String newNumber = pChar->getValue();
    newNumber.trim();

    if (newNumber.startsWith("+") && newNumber.length() >= 10) {
      emergencyNumber = newNumber;

      preferences.begin("smart_helmet", false); // Read/Write
      preferences.putString("phone", emergencyNumber);
      preferences.end();

      Serial.println("NEW NUMBER SAVED: " + emergencyNumber);
    }
  }
};

// --- DISPLAY & SERIALS ---
Adafruit_SH1106G display = Adafruit_SH1106G(128, 64, &Wire, -1);
HardwareSerial gsmSerial(2);
HardwareSerial gpsSerial(1);
TinyGPSPlus gps;

// --- DATA STRUCTURE (must match Helmet Unit) ---
typedef struct struct_message {
  bool  isHelmetWorn;
  bool  crashDetected;
  bool  alcoholDetected;
  int   alcoholLevel;
  int   tiltAngle;
  float acceleration;
} struct_message;

portMUX_TYPE dataMux = portMUX_INITIALIZER_UNLOCKED;
struct_message incomingReadings = {false, false, false, 0, 0, 0.0f};
volatile bool newPacketAvailable = false;
volatile bool crashPermanentLock = false;
volatile unsigned long lastSignalTime = 0;

// Separate alert flags so alcohol alerts never block crash SOS
bool crashAlertSent = false;
bool alcoholSmsSent = false;

// --- ESP-NOW RECEIVE CALLBACK (ESP32 Core 3.x signature) ---
void OnDataRecv(const esp_now_recv_info_t *info, const uint8_t *incomingData, int len) {
  (void)info;
  if (len != sizeof(struct_message)) return;

  portENTER_CRITICAL(&dataMux);
  memcpy(&incomingReadings, incomingData, sizeof(struct_message));
  lastSignalTime = millis();
  if (incomingReadings.crashDetected) {
    crashPermanentLock = true;
  }
  newPacketAvailable = true;
  portEXIT_CRITICAL(&dataMux);
}

void setup() {
  Serial.begin(115200);
  delay(500);

  // Load saved emergency number from flash
  preferences.begin("smart_helmet", true); // Read Only
  emergencyNumber = preferences.getString("phone", DEFAULT_EMERGENCY_NUMBER);
  preferences.end();
  Serial.println("Loaded Emergency Number: " + emergencyNumber);

  // 1. Pins — boot with ignition locked until helmet wear is confirmed
  pinMode(IGNITION_PIN, OUTPUT);
  pinMode(LIGHT_GREEN,  OUTPUT);
  pinMode(LIGHT_YELLOW, OUTPUT);
  pinMode(LIGHT_RED,    OUTPUT);
  activateLockedWarningMode();

  // 2. Display
  display.begin(0x3C, true);
  display.clearDisplay();
  display.setTextColor(SH110X_WHITE);
  display.setTextSize(2);
  display.setCursor(0, 20);
  display.println("SYSTEM\nREADY");
  display.display();

  // 3. GSM (SIM A7672S 4G)
  gsmSerial.begin(115200, SERIAL_8N1, 16, 17);

  // 4. GPS (NEO-6M)
  gpsSerial.begin(9600, SERIAL_8N1, 25, 26);

  // 5. ESP-NOW
  WiFi.mode(WIFI_STA);
  Serial.print("Bike MAC: ");
  Serial.println(WiFi.macAddress());
  if (esp_now_init() != ESP_OK) {
    Serial.println("ESP-NOW init failed");
    return;
  }
  esp_now_register_recv_cb(OnDataRecv);

  // 6. BLE Initialization
  BLEDevice::init("SmartHelmet");
  BLEServer *pServer = BLEDevice::createServer();
  pServer->setCallbacks(new MyServerCallbacks());
  BLEService *pService = pServer->createService(SERVICE_UUID);

  // TX Characteristic (Sending sensor data to Phone)
  pCharacteristic = pService->createCharacteristic(
    CHARACTERISTIC_UUID,
    BLECharacteristic::PROPERTY_NOTIFY
  );
  pCharacteristic->addDescriptor(new BLE2902());

  // RX Characteristic (Receiving emergency number from Phone)
  BLECharacteristic *pRxCharacteristic = pService->createCharacteristic(
    CHAR_RX_UUID,
    BLECharacteristic::PROPERTY_WRITE
  );
  pRxCharacteristic->setCallbacks(new MyRxCallbacks());

  pService->start();
  BLEDevice::startAdvertising();

  lastSignalTime = millis();
}

void loop() {
  // Read live GPS stream
  while (gpsSerial.available() > 0) {
    gps.encode(gpsSerial.read());
  }

  // Safely snapshot latest ESP-NOW packet
  struct_message snapshot;
  bool hasNewPacket = false;
  bool isCrashLocked = false;
  unsigned long lastRxTime = 0;

  portENTER_CRITICAL(&dataMux);
  snapshot = incomingReadings;
  hasNewPacket = newPacketAvailable;
  newPacketAvailable = false;
  isCrashLocked = crashPermanentLock;
  lastRxTime = lastSignalTime;
  portEXIT_CRITICAL(&dataMux);

  // Forward telemetry to Phone App over BLE (safe in main loop)
  if (hasNewPacket && deviceConnected && pCharacteristic != nullptr) {
    String bleData = "C," +
      String(snapshot.alcoholLevel) + "," +
      String(snapshot.tiltAngle) + "," +
      String(snapshot.acceleration, 1) + "," +
      String(snapshot.crashDetected ? 1 : 0) + "," +
      String(snapshot.isHelmetWorn ? 1 : 0);

    pCharacteristic->setValue((uint8_t *)bleData.c_str(), bleData.length());
    pCharacteristic->notify();
  }

  unsigned long currentMillis   = millis();
  unsigned long timeSinceSignal = currentMillis - lastRxTime;

  // 1. CRASH (Permanent lock until hardware EN reset)
  if (isCrashLocked) {
    activateDangerMode();
    drawScreen("CRASH!", "CALLING...");

    if (!crashAlertSent) {
      String msg = "CRASH DETECTED! HELP! ";
      if (gps.location.isValid()) {
        msg += "LOC: https://maps.google.com/?q=" +
               String(gps.location.lat(), 6) + "," +
               String(gps.location.lng(), 6);
      } else {
        msg += "GPS fix unavailable (searching satellites).";
      }

      sendSMS(msg);
      delay(2000);
      makeSmartCall();
      crashAlertSent = true;
    }
  }

  // 2. SIGNAL LOST — TIMEOUT (Bike Stopped)
  else if (timeSinceSignal > CUTOFF_TIMEOUT) {
    activateLockedWarningMode();
    drawScreen("TIMEOUT", "BIKE\nSTOPPED");
  }

  // 3. SIGNAL LOST — COUNTDOWN WARNING
  else if (timeSinceSignal > WARNING_START) {
    activateWarningMode();
    int secondsLeft = (CUTOFF_TIMEOUT - timeSinceSignal) / 1000;
    drawScreen("NO SIGNAL!", "STOP IN: \n" + String(secondsLeft) + "s");
  }

  // 4. ALCOHOL DANGER (Ignition Cut + SMS)
  else if (snapshot.alcoholLevel >= LEVEL_DANGER) {
    activateDangerMode();
    drawScreen("ALCOHOL HIGH", "VAL: " + String(snapshot.alcoholLevel));
    if (!alcoholSmsSent) {
      sendSMS("Alcohol Critical! Bike Locked.");
      alcoholSmsSent = true;
    }
  }

  // 5. ALCOHOL CAUTION
  else if (snapshot.alcoholLevel >= LEVEL_YELLOW) {
    activateWarningMode();
    drawScreen("ALCOHOL CAUTION", "VAL: " + String(snapshot.alcoholLevel));
    alcoholSmsSent = false;
  }

  // 6. ALCOHOL DETECTED
  else if (snapshot.alcoholLevel >= LEVEL_SHOW_VAL) {
    activateWarningMode();
    drawScreen("ALCOHOL DETECTED", "VAL: " + String(snapshot.alcoholLevel));
    alcoholSmsSent = false;
  }

  // 7. HELMET NOT WORN (Ignition Interlock Active)
  else if (!snapshot.isHelmetWorn) {
    activateLockedWarningMode();
    drawScreen("WARNING", "WEAR\nHELMET");
    alcoholSmsSent = false;
  }

  // 8. ALL SAFE
  else {
    activateSafeMode();
    drawScreen("SYSTEM SAFE", "RIDE SAFE");
    alcoholSmsSent = false;
  }

  delay(100);
}

// --- MODES ---
void activateSafeMode() {
  digitalWrite(IGNITION_PIN, RELAY_ON);
  digitalWrite(LIGHT_GREEN,  RELAY_OFF);
  digitalWrite(LIGHT_YELLOW, RELAY_OFFC);
  digitalWrite(LIGHT_RED,    RELAY_OFFC);
}

void activateWarningMode() {
  digitalWrite(IGNITION_PIN, RELAY_ON);
  digitalWrite(LIGHT_GREEN,  RELAY_ON);
  digitalWrite(LIGHT_YELLOW, RELAY_ONC);
  digitalWrite(LIGHT_RED,    RELAY_OFFC);
}

void activateLockedWarningMode() {
  digitalWrite(IGNITION_PIN, RELAY_OFF);
  digitalWrite(LIGHT_GREEN,  RELAY_ON);
  digitalWrite(LIGHT_YELLOW, RELAY_ONC);
  digitalWrite(LIGHT_RED,    RELAY_OFFC);
}

void activateDangerMode() {
  digitalWrite(IGNITION_PIN, RELAY_OFF);
  digitalWrite(LIGHT_GREEN,  RELAY_ON);
  digitalWrite(LIGHT_YELLOW, RELAY_OFFC);
  digitalWrite(LIGHT_RED,    RELAY_ONC);
}

// --- HELPERS ---
void makeSmartCall() {
  if (emergencyNumber == DEFAULT_EMERGENCY_NUMBER) return;
  gsmSerial.println("ATD" + emergencyNumber + ";");
  delay(10000);
  gsmSerial.println("ATH");
}

void drawScreen(String top, String mid) {
  display.clearDisplay();
  display.setCursor(0, 0);  display.setTextSize(1); display.println(top);
  display.drawLine(0, 10, 128, 10, SH110X_WHITE);
  display.setCursor(0, 15); display.setTextSize(2); display.println(mid);
  display.display();
}

void sendSMS(String msg) {
  if (emergencyNumber == DEFAULT_EMERGENCY_NUMBER) return;
  gsmSerial.println("AT+CMGF=1");                         delay(200);
  gsmSerial.print("AT+CMGS=\"" + emergencyNumber + "\"\r"); delay(500);
  gsmSerial.print(msg);                                   delay(200);
  gsmSerial.write(26);                                    delay(3000);
}