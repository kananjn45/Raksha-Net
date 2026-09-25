#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

// ================= PIN DEFINITIONS =================
#define BUTTON_PIN     4   // D4  - Red SOS Button (INPUT_PULLUP)
#define SOUND_PIN     18   // D18 - Microphone Digital Out (Scream Sensor)
#define BUZZER_PIN    19   // D19 - Deterrent Siren Buzzer
#define RED_LED_PIN   23   // D23 - Red Emergency LED (Strobe)
#define GREEN_LED_PIN  5   // D5  - Green Status LED

#define SCREEN_WIDTH  128
#define SCREEN_HEIGHT  64
#define OLED_RESET     -1
#define SCREEN_ADDRESS 0x3C

// ================= BLE DEFINITIONS =================
#define DEVICE_NAME         "Raksha-IoT-SOS"
#define SERVICE_UUID        "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define ALERT_CHAR_UUID     "beb5483e-36e1-4688-b7f5-ea07361b26a8"
#define COMMAND_CHAR_UUID   "beb5483f-36e1-4688-b7f5-ea07361b26a8"

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, OLED_RESET);

// BLE Server & Characteristics
BLEServer* pServer = NULL;
BLECharacteristic* pAlertCharacteristic = NULL;
BLECharacteristic* pCommandCharacteristic = NULL;
bool deviceConnected = false;
bool oldDeviceConnected = false;

// System States
bool alertActive = false;
String alertSource = "NONE";
unsigned long alertStartTime = 0;
unsigned long lastResetTime = 0;
unsigned long micMuteUntil = 0;
unsigned long lastHeartbeatTime = 0;

int lastButtonState = HIGH;
volatile bool soundDetected = false;
volatile unsigned long lastSoundEdge = 0;

void IRAM_ATTR soundISR() {
  soundDetected = true;
  lastSoundEdge = millis();
}

// Forward Declarations
void triggerAlert(String source);
void resetAlert();
void soundSiren();
void renderSafeScreen();
void renderSosScreen(String source);
void renderRemoteMeshScreen();
void handleCommand(String cmd);

// ================= BLE SERVER CALLBACKS =================
class ServerCallbacks: public BLEServerCallbacks {
  void onConnect(BLEServer* pServer) {
    deviceConnected = true;
    Serial.println("{\"event\":\"BLE_CONNECTED\"}");
  }

  void onDisconnect(BLEServer* pServer) {
    deviceConnected = false;
    Serial.println("{\"event\":\"BLE_DISCONNECTED\"}");
  }
};

// ================= BLE COMMAND CALLBACKS =================
class CommandCallbacks: public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *pCharacteristic) {
    String rxValue = pCharacteristic->getValue().c_str();
    if (rxValue.length() > 0) {
      rxValue.trim();
      Serial.print("{\"event\":\"BLE_CMD_RECEIVED\",\"cmd\":\"");
      Serial.print(rxValue);
      Serial.println("\"}");
      handleCommand(rxValue);
    }
  }
};

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("{\"system\":\"Raksha IoT Node v2.0 Starting...\"}");

  // Pin Configuration
  pinMode(BUTTON_PIN, INPUT_PULLUP);
  pinMode(SOUND_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(RED_LED_PIN, OUTPUT);
  pinMode(GREEN_LED_PIN, OUTPUT);

  digitalWrite(BUZZER_PIN, LOW);
  digitalWrite(RED_LED_PIN, LOW);
  digitalWrite(GREEN_LED_PIN, HIGH);

  // Initialize I2C Display (GPIO 21 SDA, GPIO 22 SCL)
  Wire.begin(21, 22);
  Wire.setClock(400000);
  if (!display.begin(SSD1306_SWITCHCAPVCC, SCREEN_ADDRESS)) {
    Serial.println("{\"warning\":\"SSD1306 allocation failed\"}");
  }

  // Configure Microphone with Hardware Interrupt (Catches rapid claps and screams)
  pinMode(SOUND_PIN, INPUT_PULLUP);
  attachInterrupt(digitalPinToInterrupt(SOUND_PIN), soundISR, CHANGE);
  Serial.println("{\"status\":\"MIC_INTERRUPT_ARMED\"}");

  // Initialize Bluetooth Low Energy (BLE)
  BLEDevice::init(DEVICE_NAME);
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  BLEService *pService = pServer->createService(SERVICE_UUID);

  // Alert Characteristic (Sends SOS Notification to Phone App)
  pAlertCharacteristic = pService->createCharacteristic(
    ALERT_CHAR_UUID,
    BLECharacteristic::PROPERTY_READ |
    BLECharacteristic::PROPERTY_NOTIFY
  );
  pAlertCharacteristic->addDescriptor(new BLE2902());

  // Command Characteristic (Receives commands from Phone App)
  pCommandCharacteristic = pService->createCharacteristic(
    COMMAND_CHAR_UUID,
    BLECharacteristic::PROPERTY_WRITE |
    BLECharacteristic::PROPERTY_WRITE_NR
  );
  pCommandCharacteristic->setCallbacks(new CommandCallbacks());

  pService->start();

  // Start BLE Advertising
  BLEAdvertising *pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(SERVICE_UUID);

  BLEAdvertisementData oScanResponseData = BLEAdvertisementData();
  oScanResponseData.setName(DEVICE_NAME);
  pAdvertising->setScanResponseData(oScanResponseData);

  pAdvertising->setScanResponse(true);
  pAdvertising->setMinPreferred(0x06);
  pAdvertising->setMinPreferred(0x12);
  BLEDevice::startAdvertising();
  Serial.println("{\"status\":\"BLE_ADVERTISING_ACTIVE\",\"device\":\"" DEVICE_NAME "\"}");

  renderSafeScreen();
}

void loop() {
  // 1. RESTART BLE ADVERTISING IF DISCONNECTED
  if (!deviceConnected && oldDeviceConnected) {
    delay(500);
    pServer->startAdvertising();
    Serial.println("{\"status\":\"BLE_ADVERTISING_RESTARTED\"}");
    oldDeviceConnected = deviceConnected;
    renderSafeScreen();
  }
  if (deviceConnected && !oldDeviceConnected) {
    oldDeviceConnected = deviceConnected;
    renderSafeScreen();
  }

  // 2. CHECK SERIAL INPUT (For USB-OTG or PC / Laptop Bridge)
  if (Serial.available() > 0) {
    String serialLine = Serial.readStringUntil('\n');
    serialLine.trim();
    if (serialLine.length() > 0) {
      handleCommand(serialLine);
    }
  }

  // 3. READ HARDWARE SENSORS
  int currentButton = digitalRead(BUTTON_PIN);
  int currentSound = digitalRead(SOUND_PIN);

  // 4. BUTTON PRESS (Tap to Send SOS, Tap to Cancel)
  if (currentButton == LOW && lastButtonState == HIGH) {
    delay(50); // Debounce
    if (digitalRead(BUTTON_PIN) == LOW) {
      if (alertActive) {
        resetAlert();
      } else {
        triggerAlert("BUTTON");
      }
      delay(300);
    }
  }
  lastButtonState = currentButton;

  // 5. ACTIVE SOS STATE (Buzzer Siren & Red LED Strobe)
  if (alertActive) {
    soundSiren();

    // 20-second safety auto-timeout backup
    if (millis() - alertStartTime > 20000) {
      resetAlert();
    }
    return;
  }

  // 6. NORMAL MONITORING STATE (Acoustic Scream / Shout / Loud Clap Detection)
  digitalWrite(GREEN_LED_PIN, HIGH);

  if (!alertActive && millis() > micMuteUntil && (millis() - lastResetTime > 3000)) {
    // Detect either hardware interrupt OR active low comparator signal from LM393
    bool micActive = (digitalRead(SOUND_PIN) == LOW);
    if (soundDetected || micActive) {
      soundDetected = false;
      triggerAlert("SCREAM");
      return;
    }
  }

  // 7. PERIODIC HEARTBEAT TELEMETRY (Every 5 seconds)
  if (millis() - lastHeartbeatTime > 5000) {
    lastHeartbeatTime = millis();
    String heartbeat = "{\"event\":\"HEARTBEAT\",\"connected\":" + String(deviceConnected ? "true" : "false") + ",\"mic\":" + String(digitalRead(SOUND_PIN)) + "}";
    Serial.println(heartbeat);
  }

  delay(15);
}

// Process Commands from Phone App (via BLE or Serial)
void handleCommand(String cmd) {
  cmd.toUpperCase();
  if (cmd == "SIREN_ON" || cmd == "TRIGGER_SOS" || cmd == "REMOTE_ALERT") {
    // Sound local siren for remote mesh/phone command.
    // CRITICAL: DO NOT NOTIFY PHONE BACK WITH SOS_TRIGGERED! (Prevents infinite feedback loop)
    alertActive = true;
    alertSource = "REMOTE_MESH";
    alertStartTime = millis();
    digitalWrite(GREEN_LED_PIN, LOW);
    renderRemoteMeshScreen();
    Serial.println("{\"status\":\"REMOTE_SIREN_ACTIVE\"}");
  } else if (cmd == "SIREN_OFF" || cmd == "RESET" || cmd == "DISMISS") {
    resetAlert();
  } else if (cmd == "PING") {
    String pong = "{\"event\":\"PONG\",\"connected\":" + String(deviceConnected ? "true" : "false") + ",\"alertActive\":" + String(alertActive ? "true" : "false") + "}";
    Serial.println(pong);
  }
}

void triggerAlert(String source) {
  alertActive = true;
  alertSource = source;
  alertStartTime = millis();
  soundDetected = false;

  digitalWrite(GREEN_LED_PIN, LOW);

  // Send JSON event over USB Serial
  String jsonPayload = "{\"event\":\"SOS_TRIGGERED\",\"source\":\"" + source + "\",\"timestamp\":" + String(millis()) + "}";
  Serial.println(jsonPayload);

  // Send BLE Notification to Mobile App ONLY for local triggers (Button or Scream)
  // NEVER for remote mesh commands, preventing phone ping-pong storms!
  if (pAlertCharacteristic != NULL && (source == "BUTTON" || source == "SCREAM")) {
    pAlertCharacteristic->setValue(jsonPayload.c_str());
    pAlertCharacteristic->notify();
    delay(10);
    pAlertCharacteristic->notify();
  }

  // Update OLED Display
  if (source == "REMOTE_MESH") {
    renderRemoteMeshScreen();
  } else {
    renderSosScreen(source);
  }
}

void resetAlert() {
  alertActive = false;
  alertSource = "NONE";
  lastResetTime = millis();
  micMuteUntil = millis() + 4000; // 4 second mute so buzzer cutoff does NOT re-trigger mic!
  soundDetected = false;

  digitalWrite(BUZZER_PIN, LOW);
  digitalWrite(RED_LED_PIN, LOW);
  digitalWrite(GREEN_LED_PIN, HIGH);

  // Send Reset Event over Serial
  String resetPayload = "{\"event\":\"ALERT_RESET\",\"timestamp\":" + String(millis()) + "}";
  Serial.println(resetPayload);

  // Send BLE Notification to Mobile App
  if (pAlertCharacteristic != NULL) {
    pAlertCharacteristic->setValue(resetPayload.c_str());
    pAlertCharacteristic->notify();
  }

  delay(40); // Power rail stabilization
  renderSafeScreen();
}

void soundSiren() {
  bool phase = (millis() / 200) % 2 == 0;
  digitalWrite(RED_LED_PIN, phase ? HIGH : LOW);

  int halfPeriodUs = phase ? 220 : 320;
  for (int i = 0; i < 40; i++) {
    digitalWrite(BUZZER_PIN, HIGH);
    delayMicroseconds(halfPeriodUs);
    digitalWrite(BUZZER_PIN, LOW);
    delayMicroseconds(halfPeriodUs);
  }
}

// LARGE, CLEAN SAFE SCREEN
void renderSafeScreen() {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  // Header: RAKSHA IoT
  display.setTextSize(2);
  display.setCursor(8, 6);
  display.println("RAKSHA IoT");

  display.drawLine(4, 26, 124, 26, SSD1306_WHITE);

  // Status: [SAFE]
  display.setTextSize(2);
  display.setCursor(28, 32);
  display.println("[SAFE]");

  // Footer: BLE and Mic Status
  display.setTextSize(1);
  display.setCursor(6, 52);
  display.print(deviceConnected ? "BLE: LINKED" : "BLE: READY");
  display.setCursor(76, 52);
  display.print(digitalRead(SOUND_PIN) == LOW ? "MIC: TRIG!" : "MIC: ARMED");

  display.display();
}

// LARGE, CLEAN SOS SENT SCREEN
void renderSosScreen(String source) {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  // Header: RAKSHA
  display.setTextSize(2);
  display.setCursor(26, 4);
  display.println("EMERGENCY");

  display.drawLine(4, 22, 124, 22, SSD1306_WHITE);

  // Status: [SOS SENT]
  display.setTextSize(2);
  display.setCursor(6, 28);
  display.println("[SOS SENT]");

  // Trigger Source Detail
  display.setTextSize(1);
  display.setCursor(4, 48);
  if (source == "SCREAM") {
    display.print("SRC: SCREAM DETECTED");
  } else {
    display.print("SRC: PHYSICAL BUTTON");
  }

  display.display();
}

// REMOTE MESH SOS DISPLAY (TRIGGERED BY NEARBY PHONE PEER)
void renderRemoteMeshScreen() {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  display.setTextSize(2);
  display.setCursor(6, 4);
  display.println("MESH ALERT");

  display.drawLine(4, 22, 124, 22, SSD1306_WHITE);

  display.setTextSize(1);
  display.setCursor(8, 28);
  display.println(">> PEER IN DANGER <<");

  display.setCursor(4, 42);
  display.println("Relayed from Mesh Node");
  display.setCursor(4, 52);
  display.println("Siren Deterrent ACTIVE");

  display.display();
}
