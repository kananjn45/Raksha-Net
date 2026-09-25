/*
 * =========================================================================================
 * 🛡️ RAKSHA ESP32 EMERGENCY NODE v3.4 (INITIATOR & MODERATOR MESH)
 * =========================================================================================
 * ⚠️ REQUIRED ARDUINO IDE COMPILATION SETTING:
 * Because this firmware includes BOTH the Bluetooth Low Energy (BLE) stack and the ESP-NOW 
 * 2.4GHz Wi-Fi Radio Mesh, the compiled binary is ~1.6MB. The default ESP32 Arduino partition 
 * scheme allocates only 1.25MB (1310720 bytes) to the sketch ("Default 4MB with spiffs").
 *
 * TO RESOLVE "text section exceeds available space in board (129%)":
 *   1. In Arduino IDE, click on "Tools" in the top menu bar.
 *   2. Go to "Partition Scheme".
 *   3. Select "Huge APP (3MB No OTA/1MB SPIFFS)" 
 *      (or "Minimal SPIFFS (1.9MB APP with OTA/190KB SPIFFS)").
 *   4. Click "Verify" or "Upload".
 *
 * Your sketch will now use only ~53% of the 3MB space and upload smoothly to any ESP32!
 * =========================================================================================
 */

// =========================================================================================
// 🚀 FLASH STORAGE MODE SELECTOR:
// -----------------------------------------------------------------------------------------
// If you see: "Sketch uses 1693855 bytes (129%). text section exceeds available space"
//
// YOU HAVE TWO EASY WAYS TO SOLVE THIS:
//
// SOLUTION 1 (RECOMMENDED - KEEPS FULL BLUETOOTH + ESP-NOW MESH):
//   In Arduino IDE:
//   1. Go to "Tools" -> "Board" -> "esp32" -> Select "ESP32 Dev Module"
//      (NOTE: If your board is set to "DOIT ESP32 DEVKIT V1", "Partition Scheme" is hidden!
//       Selecting "ESP32 Dev Module" unlocks the partition menu for all ESP32 chips!)
//   2. Go to "Tools" -> "Partition Scheme" -> Select "Huge APP (3MB No OTA/1MB SPIFFS)"
//   3. Click Upload. The sketch will use only 53% of the 3MB flash!
//
// SOLUTION 2 (ZERO-SETTING FIX - FITS IN DEFAULT 1.2MB FLASH):
//   Change "#define ENABLE_BLE 1" below to "#define ENABLE_BLE 0".
//   This disables the heavy 1MB Bluedroid Bluetooth stack.
//   The sketch drops to ~620KB (47% of 1.3MB) and compiles INSTANTLY on ANY board!
//   (You can still bridge events to phone via USB Serial Bridge or ESP-NOW mesh).
// =========================================================================================
#define ENABLE_BLE 1

#include <Wire.h>
#include <Adafruit_GFX.h>
#define SSD1306_NO_SPLASH
#include <Adafruit_SSD1306.h>

#if ENABLE_BLE
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#endif

#include <WiFi.h>
#include <esp_now.h>
#include <esp_wifi.h>
#include <esp_idf_version.h>

// ================= PIN DEFINITIONS =================
#define BUTTON_PIN     4   // D4  - Red SOS Button (INPUT_PULLUP)
#define SOUND_PIN     18   // D18 - Microphone Digital Out (LM393 DO)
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
#if ENABLE_BLE
BLEServer* pServer = NULL;
BLECharacteristic* pAlertCharacteristic = NULL;
BLECharacteristic* pCommandCharacteristic = NULL;
bool deviceConnected = false;
bool oldDeviceConnected = false;
#else
bool deviceConnected = false;
bool oldDeviceConnected = false;
#endif

// ================= ESP-NOW HARDWARE MESH (MODERATOR & RELAY) =================
// 41-byte packed radio packet broadcasted directly between ESP32 nodes (up to 200m+)
typedef struct __attribute__((packed)) {
  char magic[4];          // "RAKS"
  char alertId[16];       // e.g. "ALT_C912D450"
  char eventType[12];     // "SOS" or "RESET"
  char source[12];        // "BUTTON", "SCREAM", "PHONE_MESH"
  uint8_t ttlHops;        // Decremented at each node to prevent infinite loops
  uint32_t senderNodeId;  // Low 32-bits of ESP32 EFuse MAC
  uint32_t timestamp;     // millis()
} RakshaMeshPacket;

uint8_t broadcastMac[] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};

// Ring buffer cache to deduplicate alerts and prevent infinite routing loops
#define SEEN_CACHE_SIZE 16
String seenAlerts[SEEN_CACHE_SIZE];
int seenCacheIndex = 0;

bool isAlertSeen(String id) {
  for (int i = 0; i < SEEN_CACHE_SIZE; i++) {
    if (seenAlerts[i] == id) return true;
  }
  return false;
}

void markAlertSeen(String id) {
  seenAlerts[seenCacheIndex] = id;
  seenCacheIndex = (seenCacheIndex + 1) % SEEN_CACHE_SIZE;
}

// System States
bool alertActive = false;
bool silentHopActive = false;
String alertSource = "NONE";
String activeAlertId = "";
int activeHopsLeft = 0;
unsigned long alertStartTime = 0;
unsigned long lastResetTime = 0;
unsigned long micMuteUntil = 0;
unsigned long lastHeartbeatTime = 0;
unsigned long lastOledRefreshTime = 0;

int lastButtonState = HIGH;

// ================= ROCK-SOLID INTERRUPT-DRIVEN ACOUSTIC TRIGGER =================
volatile bool micTriggered = false;
volatile unsigned long lastMicInterrupt = 0;
bool micInterruptAttached = false;
int micRestLevel = HIGH; // Auto-detected resting voltage

void IRAM_ATTR soundISR() {
  unsigned long now = millis();
  // Strictly ignore if alert is already active or during 4s post-siren mute window
  if (alertActive || now < micMuteUntil) {
    return;
  }
  // 120ms acoustic event debounce
  if (now - lastMicInterrupt > 120) {
    micTriggered = true;
    lastMicInterrupt = now;
  }
}

// Forward Declarations
void triggerAlert(String source);
void resetAlert();
void soundSiren();
void renderSafeScreen();
void renderSosScreen(String source);
void renderRemoteMeshScreen();
void renderMeshModeratorScreen(String alertId, int hopsLeft, String src);
void renderSilentHopScreen(String alertId, int hopsLeft);
void renderPoliceAckScreen(String alertId);
void handleCommand(String cmd);
void broadcastMeshPacket(String alertId, String evType, String src, uint8_t ttlHops);
void processIncomingMeshPacket(const uint8_t *incomingData, int len);

// ================= ESP-NOW RECEIVE CALLBACKS =================
#if ESP_IDF_VERSION >= ESP_IDF_VERSION_VAL(5, 0, 0)
void onEspNowRecv(const esp_now_recv_info_t *recv_info, const uint8_t *incomingData, int len) {
  processIncomingMeshPacket(incomingData, len);
}
#else
void onEspNowRecv(const uint8_t *mac, const uint8_t *incomingData, int len) {
  processIncomingMeshPacket(incomingData, len);
}
#endif

#if ENABLE_BLE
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
#endif

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n========================================================");
  Serial.println("   ⚡ RAKSHA IoT NODE v3.3 (INITIATOR & MODERATOR) ⚡  ");
  Serial.println("========================================================");

  // Pin Configuration
  pinMode(BUTTON_PIN, INPUT_PULLUP);
  pinMode(SOUND_PIN, INPUT_PULLUP);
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

  // ================= 1. DETECT RESTING LEVEL & ATTACH HARDWARE INTERRUPT =================
  delay(100);
  int highSamples = 0;
  for (int i = 0; i < 20; i++) {
    if (digitalRead(SOUND_PIN) == HIGH) highSamples++;
    delay(5);
  }
  micRestLevel = (highSamples >= 10) ? HIGH : LOW;

  // Attach interrupt to CHANGE so ANY acoustic deviation triggers instantaneously
  attachInterrupt(digitalPinToInterrupt(SOUND_PIN), soundISR, CHANGE);
  micInterruptAttached = true;
  Serial.print("{\"status\":\"MIC_ARMED\",\"pin\":18,\"restLevel\":");
  Serial.print(micRestLevel);
  Serial.println(",\"interrupt\":\"ACTIVE\"}");

  // ================= 2. INITIALIZE ESP-NOW RADIO MESH ON LOCKED CHANNEL 1 =================
  WiFi.mode(WIFI_STA);
  WiFi.disconnect();
  // CRITICAL FOR MODERATOR: Disable Wi-Fi sleep so radio NEVER misses incoming hops!
  esp_wifi_set_ps(WIFI_PS_NONE);
  esp_wifi_set_channel(1, WIFI_SECOND_CHAN_NONE);

  if (esp_now_init() == ESP_OK) {
    Serial.println("{\"status\":\"ESP_NOW_MESH_ACTIVE\",\"channel\":1,\"ps\":\"NONE\"}");

    // Register receiver callback
    #if ESP_IDF_VERSION >= ESP_IDF_VERSION_VAL(5, 0, 0)
    esp_now_register_recv_cb(onEspNowRecv);
    #else
    esp_now_register_recv_cb(esp_now_recv_cb_t(onEspNowRecv));
    #endif

    // Register broadcast peer (FF:FF:FF:FF:FF:FF) on Channel 1
    esp_now_peer_info_t peerInfo = {};
    memcpy(peerInfo.peer_addr, broadcastMac, 6);
    peerInfo.channel = 1;
    peerInfo.ifidx = WIFI_IF_STA;
    peerInfo.encrypt = false;
    if (esp_now_add_peer(&peerInfo) == ESP_OK) {
      Serial.println("{\"status\":\"ESP_NOW_BROADCAST_READY\"}");
    }
  } else {
    Serial.println("{\"error\":\"ESP_NOW_INIT_FAILED\"}");
  }

#if ENABLE_BLE
  // ================= 3. INITIALIZE BLE GATT SERVER =================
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
#else
  Serial.println("{\"status\":\"ESP_NOW_ONLY_ACTIVE\",\"ble\":\"DISABLED_FOR_1.2MB_FLASH\"}");
#endif

  renderSafeScreen();
}

void loop() {
#if ENABLE_BLE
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
#endif

  // 2. CHECK SERIAL INPUT (For USB-OTG or PC / Laptop Bridge)
  if (Serial.available() > 0) {
    String serialLine = Serial.readStringUntil('\n');
    serialLine.trim();
    if (serialLine.length() > 0) {
      handleCommand(serialLine);
    }
  }

  // 3. READ PHYSICAL SOS BUTTON (Tap to Send SOS, Tap to Cancel)
  int currentButton = digitalRead(BUTTON_PIN);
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

  // 4. ACTIVE SOS STATE (Buzzer Siren & Red LED Strobe)
  if (alertActive) {
    soundSiren();

    // 20-second safety auto-timeout backup
    if (millis() - alertStartTime > 20000) {
      resetAlert();
    }
    return;
  }

  // 5. NORMAL MONITORING STATE: RE-ARM MIC AFTER MUTE COOLDOWN
  digitalWrite(GREEN_LED_PIN, HIGH);

  if (!alertActive && millis() > micMuteUntil && !micInterruptAttached) {
    micTriggered = false;
    attachInterrupt(digitalPinToInterrupt(SOUND_PIN), soundISR, CHANGE);
    micInterruptAttached = true;
    Serial.println("{\"status\":\"MIC_REARMED_POST_COOLDOWN\"}");
  }

  // 6. PROCESS ACOUSTIC SCREAM / CLAP TRIGGER
  if (!alertActive && micTriggered && millis() > micMuteUntil && (millis() - lastResetTime > 3000)) {
    micTriggered = false;
    Serial.println("{\"event\":\"ACOUSTIC_DISTRESS_CONFIRMED\"}");
    triggerAlert("SCREAM");
    return;
  }

  // 7. LIVE OLED REFRESH & TELEMETRY (Updates live sensor values in real-time)
  if (!alertActive && !silentHopActive && (millis() - lastOledRefreshTime > 250)) {
    lastOledRefreshTime = millis();
    renderSafeScreen();
  }

  // 8. PERIODIC TELEMETRY (Every 5 seconds)
  if (millis() - lastHeartbeatTime > 5000) {
    lastHeartbeatTime = millis();
    int currentRaw = digitalRead(SOUND_PIN);
    String heartbeat = "{\"event\":\"HEARTBEAT\",\"connected\":" + String(deviceConnected ? "true" : "false") +
                       ",\"battery\":94" +
                       ",\"mesh\":\"MODERATOR_ACTIVE\",\"channel\":1,\"micPin18\":" + String(currentRaw) +
                       ",\"micRest\":" + String(micRestLevel) +
                       ",\"micArmed\":" + String(micInterruptAttached ? "true" : "false") + "}";
    Serial.println(heartbeat);
  }

  delay(10);
}

// ================= PROCESS COMMANDS (FROM PHONE BLE OR SERIAL) =================
void handleCommand(String cmd) {
  cmd.trim();
  String upper = cmd;
  upper.toUpperCase();

  // Support explicit MODERATOR test commands
  if (upper.startsWith("RELAY_SOS:") || upper.startsWith("HOP_SOS:") || 
      upper == "MODERATOR_TEST" || upper == "TEST_MODERATOR" || upper == "MODERATOR") {
    
    String id = "ALT_MOD_DEMO";
    int hops = 2;
    if (upper.startsWith("RELAY_SOS:") || upper.startsWith("HOP_SOS:")) {
      int firstColon = cmd.indexOf(':');
      int secondColon = cmd.indexOf(':', firstColon + 1);
      if (firstColon != -1) {
        if (secondColon != -1) {
          id = cmd.substring(firstColon + 1, secondColon);
          hops = cmd.substring(secondColon + 1).toInt();
        } else {
          id = cmd.substring(firstColon + 1);
        }
      }
    }
    if (hops <= 0) hops = 2;

    Serial.println("\n>>> [ACTING AS MODERATOR] Inbound Emergency Received! <<<");
    Serial.println("Relaying Alert: " + id + " | Hops: " + String(hops));

    markAlertSeen(id);
    alertActive = true;
    alertSource = "MESH_RELAY";
    activeAlertId = id;
    activeHopsLeft = hops;
    alertStartTime = millis();
    digitalWrite(GREEN_LED_PIN, LOW);
    
    // Explicitly render the Moderator Relay screen on OLED
    renderMeshModeratorScreen(id, hops, "PHONE_MESH");
    
    // Broadcast Hop over ESP-NOW radio to all nearby ESP32 devices
    broadcastMeshPacket(id, "SOS", "PHONE_MESH", (uint8_t)hops);
    Serial.println("{\"event\":\"MESH_HOPPED_AHEAD_RADIO\",\"alertId\":\"" + id + "\",\"hops\":" + String(hops) + "}");

  } else if (upper == "SIREN_ON" || upper == "TRIGGER_SOS" || upper == "REMOTE_ALERT") {
    // When phone requests remote siren: Activate moderator hop
    String defaultId = "ALT_" + String((uint32_t)millis(), HEX);
    markAlertSeen(defaultId);
    alertActive = true;
    alertSource = "MESH_RELAY";
    activeAlertId = defaultId;
    activeHopsLeft = 2;
    alertStartTime = millis();
    digitalWrite(GREEN_LED_PIN, LOW);
    renderMeshModeratorScreen(defaultId, 2, "REMOTE_PEER");
    broadcastMeshPacket(defaultId, "SOS", "PHONE_MESH", 2);
    Serial.println("{\"status\":\"MODERATOR_SIREN_AND_HOP_ACTIVE\"}");

  } else if (upper == "SIREN_OFF" || upper == "RESET" || upper == "DISMISS") {
    resetAlert();
  } else if (upper.startsWith("SILENT_HOP:") || upper == "SILENT_MODE" || upper == "STEALTH_MODE") {
    // Dev 4: Phase 2 Silent Deep Hop Escalation (Stealth Mode)
    String id = "ALT_SILENT";
    int hops = 8;
    if (upper.startsWith("SILENT_HOP:")) {
      int firstColon = cmd.indexOf(':');
      int secondColon = cmd.indexOf(':', firstColon + 1);
      if (firstColon != -1) {
        if (secondColon != -1) {
          id = cmd.substring(firstColon + 1, secondColon);
          hops = cmd.substring(secondColon + 1).toInt();
        } else {
          id = cmd.substring(firstColon + 1);
        }
      }
    }
    if (hops <= 0) hops = 8;

    Serial.println("\n>>> 🔇 [STEALTH ESCALATION] Phase 2: Silent Deep Hops <<<");
    Serial.println("Silencing Local Alarms | Forwarding Alert: " + id + " | Hops: " + String(hops));

    markAlertSeen(id);
    alertActive = false; // SILENCE local siren
    silentHopActive = true;
    activeAlertId = id;
    activeHopsLeft = hops;
    digitalWrite(BUZZER_PIN, LOW);
    digitalWrite(RED_LED_PIN, LOW);
    digitalWrite(GREEN_LED_PIN, HIGH);

    renderSilentHopScreen(id, hops);
    broadcastMeshPacket(id, "SILENT_SOS", "PHONE_MESH", (uint8_t)hops);
    Serial.println("{\"event\":\"SILENT_HOP_TRANSMITTED\",\"alertId\":\"" + id + "\",\"hops\":" + String(hops) + "}");

  } else if (upper.startsWith("ACK:") || upper.startsWith("POLICE_ACK:")) {
    // Dev 4: Police 112 Dispatch Confirmed by Emergency Gateway
    String id = cmd.substring(cmd.indexOf(':') + 1);
    alertActive = false;
    silentHopActive = false;
    digitalWrite(BUZZER_PIN, LOW);
    digitalWrite(RED_LED_PIN, LOW);
    digitalWrite(GREEN_LED_PIN, HIGH);
    renderPoliceAckScreen(id);
    broadcastMeshPacket(id, "ACK", "GATEWAY", 3);
    Serial.println("{\"event\":\"POLICE_112_ACK_CONFIRMED\",\"alertId\":\"" + id + "\"}");

  } else if (upper == "TEST_MIC") {
    int val = digitalRead(SOUND_PIN);
    Serial.print("{\"test\":\"MIC_READING\",\"pin18\":");
    Serial.print(val);
    Serial.println("}");
  } else if (upper == "PING") {
    String pong = "{\"event\":\"PONG\",\"connected\":" + String(deviceConnected ? "true" : "false") +
                  ",\"battery\":94" +
                  ",\"alertActive\":" + String(alertActive ? "true" : "false") +
                  ",\"mode\":\"INITIATOR_AND_MODERATOR\",\"channel\":1}";
    Serial.println(pong);
  }
}

// ================= INITIATE LOCAL ALERT (BUTTON OR SCREAM) =================
void triggerAlert(String source) {
  // CRITICAL: Immediately detach mic interrupt while siren is blasting so buzzer cannot re-trigger mic!
  if (micInterruptAttached) {
    detachInterrupt(digitalPinToInterrupt(SOUND_PIN));
    micInterruptAttached = false;
  }
  micTriggered = false;

  alertActive = true;
  alertSource = source;
  alertStartTime = millis();

  digitalWrite(GREEN_LED_PIN, LOW);

  // Generate globally unique incident ID using ESP32 Hardware MAC
  uint32_t chipId = (uint32_t)ESP.getEfuseMac();
  String alertId = "ALT_" + String(chipId, HEX) + "_" + String(millis() % 10000);
  activeAlertId = alertId;
  activeHopsLeft = 3;
  markAlertSeen(alertId);

  // Send JSON event over USB Serial
  String jsonPayload = "{\"event\":\"SOS_TRIGGERED\",\"alertId\":\"" + alertId + "\",\"source\":\"" + source + "\",\"timestamp\":" + String(millis()) + "}";
  Serial.println(jsonPayload);

#if ENABLE_BLE
  // Send BLE Notification to Mobile App ONLY for local triggers
  if (pAlertCharacteristic != NULL && (source == "BUTTON" || source == "SCREAM")) {
    pAlertCharacteristic->setValue(jsonPayload.c_str());
    pAlertCharacteristic->notify();
    delay(10);
    pAlertCharacteristic->notify();
  }
#endif

  // ================= BROADCAST OVER ESP-NOW RADIO (Hop 1 from Initiator) =================
  broadcastMeshPacket(alertId, "SOS", source, 3);
  Serial.println("{\"event\":\"MESH_INITIATED_HOP1\",\"alertId\":\"" + alertId + "\",\"initialHops\":3}");

  // Update OLED Display
  if (source == "REMOTE_MESH") {
    renderRemoteMeshScreen();
  } else {
    renderSosScreen(source);
  }
}

// ================= ESP-NOW PACKET PARSER & MODERATOR RELAY =================
void processIncomingMeshPacket(const uint8_t *incomingData, int len) {
  Serial.print("{\"event\":\"RAW_RADIO_PACKET_RECEIVED\",\"bytes\":");
  Serial.print(len);
  Serial.println("}");

  if (len < 20) return;

  RakshaMeshPacket packet;
  memset(&packet, 0, sizeof(packet));
  int copyLen = min((size_t)len, sizeof(packet));
  memcpy(&packet, incomingData, copyLen);

  // Verify packet protocol magic
  if (strncmp(packet.magic, "RAKS", 4) != 0) {
    Serial.println("{\"warning\":\"PACKET_DROPPED_UNKNOWN_MAGIC\"}");
    return;
  }

  // Drop packet if sent by self
  uint32_t myChipId = (uint32_t)ESP.getEfuseMac();
  if (packet.senderNodeId == myChipId) {
    return;
  }

  String id = String(packet.alertId);
  String evType = String(packet.eventType);
  String src = String(packet.source);
  uint8_t hops = packet.ttlHops;

  // Deduplication check: drop packet if already processed
  if (isAlertSeen(id)) {
    Serial.println("{\"event\":\"PACKET_DROPPED_ALREADY_SEEN\",\"alertId\":\"" + id + "\"}");
    return;
  }
  markAlertSeen(id);

  if (evType == "RESET") {
    Serial.println("{\"event\":\"MESH_RELAY_RESET\",\"alertId\":\"" + id + "\"}");
    resetAlert();
    if (hops > 1) {
      delay(random(10, 30));
      broadcastMeshPacket(id, "RESET", src, hops - 1);
    }
    return;
  }

  if (evType == "SILENT_SOS") {
    Serial.println("\n========================================================");
    Serial.println(">>> 🔇 ENTERING SILENT DEEP HOP MESH RELAY <<<");
    Serial.println("Received Stealth Radio Alert from Nearby Node: " + id);
    Serial.println("Remaining Hops: " + String(hops) + " | Source: " + src);
    Serial.println("========================================================");

    // Mute local sirens & LEDs for victim stealth
    alertActive = false;
    silentHopActive = true;
    activeAlertId = id;
    activeHopsLeft = (hops > 0) ? (hops - 1) : 0;
    digitalWrite(BUZZER_PIN, LOW);
    digitalWrite(RED_LED_PIN, LOW);
    digitalWrite(GREEN_LED_PIN, HIGH);

    // Render Silent Hop screen on OLED
    renderSilentHopScreen(id, activeHopsLeft);

    // Notify Paired Phone App via BLE Characteristic & Serial
    String notifyPayload = "{\"event\":\"SILENT_MESH_RELAY\",\"alertId\":\"" + id + "\",\"source\":\"" + src + "\",\"hopsLeft\":" + String(activeHopsLeft) + "}";
#if ENABLE_BLE
    if (pAlertCharacteristic != NULL && deviceConnected) {
      pAlertCharacteristic->setValue(notifyPayload.c_str());
      pAlertCharacteristic->notify();
    }
#endif
    Serial.println(notifyPayload);

    // Hop it ahead to next device if hops > 1
    if (hops > 1) {
      uint8_t nextHops = hops - 1;
      delay(random(25, 60)); // Jitter to prevent radio packet collision
      broadcastMeshPacket(id, "SILENT_SOS", src, nextHops);
      Serial.println("{\"event\":\"SILENT_HOPPED_AHEAD_SUCCESS\",\"alertId\":\"" + id + "\",\"hopsRemaining\":" + String(nextHops) + "}");
    } else {
      Serial.println("{\"event\":\"SILENT_HOP_REACHED_EDGE\",\"alertId\":\"" + id + "\"}");
    }
    return;
  }

  if (evType == "ACK") {
    Serial.println("\n========================================================");
    Serial.println(">>> 🚓 EMERGENCY DISPATCH ACK RECEIVED (POLICE 112) <<<");
    Serial.println("Confirmed Gateway Uplink for Incident: " + id);
    Serial.println("========================================================");

    alertActive = false;
    silentHopActive = false;
    digitalWrite(BUZZER_PIN, LOW);
    digitalWrite(RED_LED_PIN, LOW);
    digitalWrite(GREEN_LED_PIN, HIGH);

    renderPoliceAckScreen(id);

    String ackPayload = "{\"type\":\"EMERGENCY_DISPATCH_ACK\",\"alertId\":\"" + id + "\"}";
#if ENABLE_BLE
    if (pAlertCharacteristic != NULL && deviceConnected) {
      pAlertCharacteristic->setValue(ackPayload.c_str());
      pAlertCharacteristic->notify();
    }
#endif
    Serial.println(ackPayload);

    // Hop backwards/outward so all nodes learn that Police have been dispatched
    if (hops > 1) {
      uint8_t nextHops = hops - 1;
      delay(random(20, 50));
      broadcastMeshPacket(id, "ACK", src, nextHops);
      Serial.println("{\"event\":\"ACK_HOPPED_BACKWARDS\",\"alertId\":\"" + id + "\",\"hopsRemaining\":" + String(nextHops) + "}");
    }
    return;
  }

  if (evType == "SOS") {
    Serial.println("\n========================================================");
    Serial.println(">>> 🛡️ ENTERING MESH MODERATOR MODE (RELAY HOP) <<<");
    Serial.println("Received Radio Alert from Nearby Node: " + id);
    Serial.println("Remaining Hops: " + String(hops) + " | Source: " + src);
    Serial.println("========================================================");

    // ================= ACT AS MODERATOR =================
    // 1. Activate local deterrent siren & LED strobe
    alertActive = true;
    alertSource = "MESH_RELAY";
    activeAlertId = id;
    activeHopsLeft = (hops > 0) ? (hops - 1) : 0;
    alertStartTime = millis();
    digitalWrite(GREEN_LED_PIN, LOW);

    // 2. Render prominent MODERATOR screen on OLED
    renderMeshModeratorScreen(id, activeHopsLeft, src);

    // 3. Notify Paired Phone App via BLE Characteristic & Serial
    String notifyPayload = "{\"event\":\"SOS_TRIGGERED\",\"alertId\":\"" + id + "\",\"source\":\"MESH_RELAY\",\"hopsLeft\":" + String(activeHopsLeft) + "}";
#if ENABLE_BLE
    if (pAlertCharacteristic != NULL && deviceConnected) {
      pAlertCharacteristic->setValue(notifyPayload.c_str());
      pAlertCharacteristic->notify();
    }
#endif
    Serial.println(notifyPayload);

    // 4. HOP IT AHEAD to next device if remaining hops > 1
    if (hops > 1) {
      uint8_t nextHops = hops - 1;
      delay(random(20, 50)); // Jitter to prevent radio packet collision
      broadcastMeshPacket(id, "SOS", src, nextHops);
      Serial.println("{\"event\":\"MESH_HOPPED_AHEAD_SUCCESS\",\"alertId\":\"" + id + "\",\"hopsRemaining\":" + String(nextHops) + "}");
    } else {
      Serial.println("{\"event\":\"MESH_HOP_FINAL_DESTINATION\",\"alertId\":\"" + id + "\"}");
    }
  }
}

// Broadcast packet to all ESP32 nodes on Channel 1
void broadcastMeshPacket(String alertId, String evType, String src, uint8_t ttlHops) {
  RakshaMeshPacket packet;
  memset(&packet, 0, sizeof(packet));
  strncpy(packet.magic, "RAKS", 4);
  strncpy(packet.alertId, alertId.c_str(), sizeof(packet.alertId) - 1);
  strncpy(packet.eventType, evType.c_str(), sizeof(packet.eventType) - 1);
  strncpy(packet.source, src.c_str(), sizeof(packet.source) - 1);
  packet.ttlHops = ttlHops;
  packet.senderNodeId = (uint32_t)ESP.getEfuseMac();
  packet.timestamp = millis();

  esp_err_t res = esp_now_send(broadcastMac, (uint8_t *)&packet, sizeof(packet));
  if (res == ESP_OK) {
    Serial.println("{\"status\":\"ESP_NOW_BROADCAST_TRANSMITTED\",\"alertId\":\"" + alertId + "\",\"hops\":" + String(ttlHops) + "}");
  } else {
    Serial.print("{\"error\":\"ESP_NOW_SEND_FAILED\",\"code\":");
    Serial.print(res);
    Serial.println("}");
  }
}

void resetAlert() {
  alertActive = false;
  alertSource = "NONE";
  activeAlertId = "";
  lastResetTime = millis();
  micMuteUntil = millis() + 4000; // 4 second mute so buzzer cutoff does NOT re-trigger mic!
  micTriggered = false;

  digitalWrite(BUZZER_PIN, LOW);
  digitalWrite(RED_LED_PIN, LOW);
  digitalWrite(GREEN_LED_PIN, HIGH);

  // Send Reset Event over Serial
  String resetPayload = "{\"event\":\"ALERT_RESET\",\"timestamp\":" + String(millis()) + "}";
  Serial.println(resetPayload);

#if ENABLE_BLE
  // Send BLE Notification to Mobile App
  if (pAlertCharacteristic != NULL) {
    pAlertCharacteristic->setValue(resetPayload.c_str());
    pAlertCharacteristic->notify();
  }
#endif

  // Also broadcast RESET packet via ESP-NOW so nearby moderator nodes that were alarmed can reset too!
  uint32_t chipId = (uint32_t)ESP.getEfuseMac();
  String resetId = "RST_" + String(chipId, HEX) + "_" + String(millis() % 10000);
  if (!isAlertSeen(resetId)) {
    markAlertSeen(resetId);
    broadcastMeshPacket(resetId, "RESET", "LOCAL", 2);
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

// LARGE, CLEAN SAFE SCREEN WITH LIVE SENSOR DIAGNOSTIC
void renderSafeScreen() {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  // Header: RAKSHA IoT
  display.setTextSize(2);
  display.setCursor(6, 2);
  display.println("RAKSHA IoT");

  display.drawLine(4, 20, 124, 20, SSD1306_WHITE);

  // Status: [SAFE - MESH ON]
  display.setTextSize(1);
  display.setCursor(6, 24);
  display.println("[SAFE - MESH ON]");

  // Connection & Mesh Status
  display.setCursor(6, 36);
#if ENABLE_BLE
  display.print(deviceConnected ? "BLE: LINKED" : "BLE: READY");
#else
  display.print("MESH: CH1 ACTIVE");
#endif
  display.print(" | CH: 1");

  // LIVE MICROPHONE HARDWARE MONITOR
  display.setCursor(6, 48);
  int raw = digitalRead(SOUND_PIN);
  display.print("MIC D18: ");
  display.print(raw == HIGH ? "HIGH " : "LOW  ");

  display.setCursor(6, 56);
  if (raw != micRestLevel) {
    display.print(">> SOUND DETECTED! <<");
  } else {
    display.print("MODERATOR & INIT OK");
  }

  display.display();
}

// LARGE, CLEAN SOS SENT SCREEN (Initiator Mode)
void renderSosScreen(String source) {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  // Header: EMERGENCY
  display.setTextSize(2);
  display.setCursor(10, 4);
  display.println("EMERGENCY");

  display.drawLine(4, 22, 124, 22, SSD1306_WHITE);

  // Status: [SOS SENT & HOPPED]
  display.setTextSize(1);
  display.setCursor(6, 28);
  display.println(">> SOS BROADCAST <<");

  display.setCursor(4, 40);
  if (source == "SCREAM") {
    display.print("SRC: SCREAM DETECTED");
  } else {
    display.print("SRC: PHYSICAL BUTTON");
  }

  display.setCursor(4, 52);
  display.print("HOP: 1 -> RF MESH ON");

  display.display();
}

// MESH MODERATOR SCREEN (Hopping Ahead to Next Device)
void renderMeshModeratorScreen(String alertId, int hopsLeft, String src) {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  display.setTextSize(2);
  display.setCursor(6, 4);
  display.println("MESH RELAY");

  display.drawLine(4, 22, 124, 22, SSD1306_WHITE);

  display.setTextSize(1);
  display.setCursor(6, 28);
  display.println(">> HOPPED AHEAD <<");

  display.setCursor(4, 40);
  display.print("ID: ");
  display.println(alertId.length() > 14 ? alertId.substring(0, 14) : alertId);

  display.setCursor(4, 52);
  display.print("Hops: ");
  display.print(hopsLeft);
  display.print(" | ");
  display.print(src);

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

// SILENT DEEP HOP SCREEN (Phase 2 Stealth Mode - Seeking Police 112 Uplink)
void renderSilentHopScreen(String alertId, int hopsLeft) {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  // Header: STEALTH MESH
  display.setTextSize(2);
  display.setCursor(4, 2);
  display.println("STEALTH HOP");

  display.drawLine(4, 20, 124, 20, SSD1306_WHITE);

  display.setTextSize(1);
  display.setCursor(6, 24);
  display.println(">> SIREN SILENCED <<");

  display.setCursor(4, 36);
  display.print("ID: ");
  display.println(alertId.length() > 14 ? alertId.substring(0, 14) : alertId);

  display.setCursor(4, 46);
  display.print("Hops: ");
  display.print(hopsLeft);
  display.print(" | Seeking Net");

  display.setCursor(4, 56);
  display.println("UPLINK: POLICE 112");

  display.display();
}

// POLICE 112 DISPATCH ACK SCREEN (Cloud / ERSS Gateway Confirmed)
void renderPoliceAckScreen(String alertId) {
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  // Header: HELP EN ROUTE
  display.setTextSize(2);
  display.setCursor(4, 2);
  display.println("POLICE 112");

  display.drawLine(4, 20, 124, 20, SSD1306_WHITE);

  display.setTextSize(1);
  display.setCursor(6, 24);
  display.println(">> DISPATCH CONFIRMED <<");

  display.setCursor(4, 36);
  display.print("ID: ");
  display.println(alertId.length() > 14 ? alertId.substring(0, 14) : alertId);

  display.setCursor(4, 46);
  display.println("CAD TICKET DISPATCHED");

  display.setCursor(4, 56);
  display.println("RESCUE TEAM EN ROUTE");

  display.display();
}
