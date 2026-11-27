/**
 * SMART HELMET - BIKE UNIT V2 (App Configurable)
 * Receives ESP-NOW from Helmet → Controls Relay/Lights/GSM
 * → Sends live sensor data to Phone App via BLE
 * → Receives Emergency Number from App via BLE and saves to Flash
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
#include <Preferences.h> // <-- NEW: Flash Memory Library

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
#define WARNING_START   5000
#define CUTOFF_TIMEOUT  60000

// --- BLE CONFIG ---
#define SERVICE_UUID        "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CHARACTERISTIC_UUID "beb5483e-36e1-4688-b7f5-ea07361b26a8" // TX (Sends data to App)
#define CHAR_RX_UUID        "c0de0001-feed-4688-b7f5-ea07361b26a8" // RX (Receives number from App)

BLECharacteristic *pCharacteristic;
bool deviceConnected = false;

// --- PREFERENCES (Flash Storage) ---
Preferences preferences;
String emergencyNumber = "+917299969296"; // Default fallback number

// --- BLE SERVER CONNECTION CALLBACKS ---
class MyServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* pServer)    { deviceConnected = true; }
  void onDisconnect(BLEServer* pServer) {
    deviceConnected = false;
    BLEDevice::startAdvertising();
  }
};

// --- NEW: BLE RECEIVE CALLBACK FOR PHONE NUMBER ---
class MyRxCallbacks: public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *pChar) {
    std::string rxValue = pChar->getValue();
    
    if (rxValue.length() > 0) {
      String newNumber = String(rxValue.c_str());
      newNumber.trim(); // Clean up any invisible spaces sent by the app
      
      // Basic validation: ensure it looks like a phone number
      if (newNumber.startsWith("+") && newNumber.length() >= 10) {
        emergencyNumber = newNumber;
        
        // Save it permanently to the ESP32's flash memory
        preferences.begin("smart_helmet", false); // false = Read/Write mode
        preferences.putString("phone", emergencyNumber);
        preferences.end();
        
        Serial.println("NEW NUMBER SAVED: " + emergencyNumber);
      }
    }
  }
};

// --- DISPLAY & SERIALS ---
Adafruit_SH1106G display = Adafruit_SH1106G(128, 64, &Wire, -1);
HardwareSerial gsmSerial(2);
HardwareSerial gpsSerial(1);
TinyGPSPlus gps;

// --- DATA STRUCTURE (must match Helmet) ---
typedef struct struct_message {
  bool  isHelmetWorn;
  bool  crashDetected;
  bool  alcoholDetected;
  int   alcoholLevel;
  int   tiltAngle;
  float acceleration;
} struct_message;

struct_message incomingReadings;
bool crashPermanentLock = false;
bool smsSent = false;
unsigned long lastSignalTime = 0;

// --- ESP-NOW RECEIVE CALLBACK ---
void OnDataRecv(const uint8_t *mac, const uint8_t *incomingData, int len) {
  memcpy(&incomingReadings, incomingData, sizeof(incomingReadings));
  lastSignalTime = millis();
  if (incomingReadings.crashDetected) crashPermanentLock = true;

  // Send to Phone App via BLE
  if (deviceConnected) {
    String bleData = "C," +
      String(incomingReadings.alcoholLevel) + "," +
      String(incomingReadings.tiltAngle) + "," +
      String(incomingReadings.acceleration, 1) + "," +
      String(incomingReadings.crashDetected ? 1 : 0) + "," +
      String(incomingReadings.isHelmetWorn ? 1 : 0);

    pCharacteristic->setValue(bleData.c_str());
    pCharacteristic->notify();
  }
}

void setup() {
  Serial.begin(115200);

  // --- NEW: Load saved number on boot ---
  preferences.begin("smart_helmet", true); // true = Read Only mode
  emergencyNumber = preferences.getString("phone", "+917299969296"); // Uses default if nothing saved yet
  preferences.end();
  Serial.println("Loaded Emergency Number: " + emergencyNumber);

  // 1. Pins
  pinMode(IGNITION_PIN, OUTPUT);
  pinMode(LIGHT_GREEN,  OUTPUT);
  pinMode(LIGHT_YELLOW, OUTPUT);
  pinMode(LIGHT_RED,    OUTPUT);
  activateSafeMode();

  // 2. Display
  display.begin(0x3C, true);
  display.clearDisplay();
  display.setTextColor(SH110X_WHITE);
  display.setTextSize(2);
  display.setCursor(0, 20);
  display.println("SYSTEM\nREADY");
  display.display();

  // 3. GSM
  gsmSerial.begin(115200, SERIAL_8N1, 16, 17);

  // 4. GPS
  gpsSerial.begin(9600, SERIAL_8N1, 25, 26);

  // 5. ESP-NOW
  WiFi.mode(WIFI_STA);
  if (esp_now_init() != ESP_OK) return;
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

  // --- NEW: RX Characteristic (Receiving number from Phone) ---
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
  unsigned long currentMillis  = millis();
  unsigned long timeSinceSignal = currentMillis - lastSignalTime;

  // Read GPS
  while (gpsSerial.available() > 0) gps.encode(gpsSerial.read());

  // 1. CRASH
  if (crashPermanentLock) {
    activateDangerMode();
    drawScreen("CRASH!", "CALLING...");
    
    if (!smsSent) {
      // Hardcoded link for the presentation
      String msg = "CRASH DETECTED! HELP! LOC: https://maps.google.com/?q=Murugappa+Polytechnic+College";
      
      sendSMS(msg); 
      delay(2000);
      makeSmartCall();
      smsSent = true;
    }
  }

  // 2. SIGNAL LOST
  else if (timeSinceSignal > CUTOFF_TIMEOUT) {
    digitalWrite(IGNITION_PIN, RELAY_OFF);
    digitalWrite(LIGHT_GREEN,  RELAY_ON);
    digitalWrite(LIGHT_YELLOW, RELAY_ONC);
    digitalWrite(LIGHT_RED,    RELAY_OFF);
    drawScreen("TIMEOUT", "BIKE\nSTOPPED");
  }
  else if (timeSinceSignal > WARNING_START) {
    digitalWrite(IGNITION_PIN, RELAY_ON);
    digitalWrite(LIGHT_GREEN,  RELAY_ON);
    digitalWrite(LIGHT_YELLOW, RELAY_ONC);
    digitalWrite(LIGHT_RED,    RELAY_OFFC);
    int secondsLeft = (CUTOFF_TIMEOUT - timeSinceSignal) / 1000;
    drawScreen("NO SIGNAL!", "STOP IN: \n" + String(secondsLeft) + "s");
  }

  // 3. ALCOHOL DANGER
  else if (incomingReadings.alcoholLevel >= LEVEL_DANGER) {
    activateDangerMode();
    drawScreen("ALCOHOL HIGH", "VAL: " + String(incomingReadings.alcoholLevel));
    if (!smsSent) { sendSMS("Alcohol Critical! Bike Locked."); smsSent = true; }
  }

  // 4. ALCOHOL WARNING
  else if (incomingReadings.alcoholLevel >= LEVEL_YELLOW) {
    activateWarningMode();
    drawScreen("ALCOHOL CAUTION", "VAL: " + String(incomingReadings.alcoholLevel));
    smsSent = false;
  }

  // 5. ALCOHOL DETECTED
  else if (incomingReadings.alcoholLevel >= LEVEL_SHOW_VAL) {
    activateWarningMode();
    drawScreen("ALCOHOL DETECTED", "VAL: " + String(incomingReadings.alcoholLevel));
    smsSent = false;
  }

  // 6. HELMET NOT WORN
  else if (!incomingReadings.isHelmetWorn) {
    digitalWrite(IGNITION_PIN, RELAY_ON);
    digitalWrite(LIGHT_GREEN,  RELAY_ON);
    digitalWrite(LIGHT_YELLOW, RELAY_ONC);
    digitalWrite(LIGHT_RED,    RELAY_OFFC);
    drawScreen("WARNING", "WEAR\nHELMET");
  }

  // 7. ALL SAFE
  else {
    activateSafeMode();
    drawScreen("SYSTEM SAFE", "RIDE SAFE");
    smsSent = false;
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
void activateDangerMode() {
  digitalWrite(IGNITION_PIN, RELAY_OFF);
  digitalWrite(LIGHT_GREEN,  RELAY_ON);
  digitalWrite(LIGHT_YELLOW, RELAY_OFFC);
  digitalWrite(LIGHT_RED,    RELAY_ONC);
}

// --- HELPERS ---
void makeSmartCall() {
  // --- NEW: Uses the dynamically saved number ---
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
  // --- NEW: Injects the dynamically saved number ---
  gsmSerial.println("AT+CMGF=1");         delay(200);
  gsmSerial.print("AT+CMGS=\"" + emergencyNumber + "\"\r"); delay(500);
  gsmSerial.print(msg);                   delay(200);
  gsmSerial.write(26);                    delay(3000);
}