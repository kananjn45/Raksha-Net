# ⚡ IoT Hardware & Embedded Firmware Specification
## Raksha: Offline Peer-to-Peer Emergency Mesh Network & IoT Safety System

---

## 1. Hardware Architecture Overview
The Raksha IoT Node is a compact, body-worn or fixed emergency sentinel powered by an **Espressif ESP32-WROOM-32** microcontroller. It bridges low-latency tactile and acoustic sensors with the smartphone app over Bluetooth Low Energy (BLE) and high-speed UART Serial.

```
                  ┌──────────────────────┐
                  │   ESP32 MCU (3.3V)   │
                  └──────────┬───────────┘
         ┌───────────────────┼───────────────────┐
         │                   │                   │
  [GPIO 4 (D4)]       [GPIO 18 (D18)]     [GPIO 19 (D19)]
  Tactile Button      Microphone Module   Piezo Siren Buzzer
  (INPUT_PULLUP)      (Digital Comparator) (Dual-freq PWM)
         │                   │                   │
  [GPIO 23 (D23)]     [GPIO 5 (D5)]       [I2C: 21 SDA, 22 SCL]
  Red Emergency LED   Green Status LED    SSD1306 128x64 OLED
```

---

## 2. Electrical Pinout & Component Bill of Materials (BOM)

| Item | Component | ESP32 Pin | Mode | Electrical Specs |
| :--- | :--- | :--- | :--- | :--- |
| **U1** | ESP32-WROOM-32 DevKit | Core | Master MCU | $3.3\text{V}$ logic, Dual-core $240\text{ MHz}$, BLE 4.2 |
| **SW1**| Momentary Red Push Button | **GPIO 4** | `INPUT_PULLUP` | Active-LOW, internal $45\text{ k}\Omega$ pullup resistor |
| **S1** | Sound / Microphone Sensor | **GPIO 18**| `INPUT` | Digital Out (DO), LM393 comparator, potentiometer |
| **LS1**| Piezoelectric Buzzer | **GPIO 19**| `OUTPUT` | $85\text{ dB} @ 10\text{ cm}$, dual-tone square wave |
| **D1** | Red Emergency LED | **GPIO 23**| `OUTPUT` | High-brightness $5\text{ mm}$, $220\Omega$ series resistor |
| **D2** | Green Armed LED | **GPIO 5** | `OUTPUT` | Standard $5\text{ mm}$, $330\Omega$ series resistor |
| **DIS1**| SSD1306 OLED Display | **GPIO 21, 22**| `I2C` | $128\times 64$ pixels, I2C address `0x3C`, $400\text{ kHz}$ |

---

## 3. Acoustic Scream Detection Algorithm

```
    Acoustic Sound Wave
           │
           ▼
    [ Microphone Sensor ] ──> Analog to LM393 Comparator
                                      │
                                      ▼ Digital Out (DO)
                               [ ESP32 GPIO 18 ]
                                      │
               Is State != Baseline? ─┴─ No ──> [ Idle / Armed ]
                        │ Yes
                        ▼
               Sample 15 iterations (6ms delay)
                        │
             Detections >= 6 out of 15?
               ├── Yes ──> [ TRIGGER SOS (Source: SCREAM) ]
               └── No  ──> [ Discard Noise Transient ]
```

- **Calibration Routine**: Upon boot, reads 10 digital samples ($20\text{ ms}$ interval) to determine ambient noise baseline.
- **Debouncing & Stabilization**: Following an alert reset, the microphone sensor is muted for $2500\text{ ms}$ to allow decoupling capacitors and power rails to stabilize.

---

## 4. BLE GATT Profile Specifications

### 4.1 Service & Characteristic UUIDs
- **Primary Service**: `4fafc201-1fb5-459e-8fcc-c5c9c331914b`
- **Alert Characteristic (Notify / Read)**:
  - UUID: `beb5483e-36e1-4688-b7f5-ea07361b26a8`
  - Payloads Transmitted:
    - SOS Triggered: `{"event":"SOS_TRIGGERED","source":"BUTTON"|"SCREAM","timestamp":...}`
    - Alert Reset: `{"event":"ALERT_RESET","timestamp":...}`
    - Telemetry Heartbeat: `{"event":"HEARTBEAT","connected":true,"mic":0}`
- **Command Characteristic (Write)**:
  - UUID: `beb5483f-36e1-4688-b7f5-ea07361b26a8`
  - Inbound Commands Accepted:
    - `"SIREN_ON"` / `"TRIGGER_SOS"`: Activates hardware buzzer & strobe.
    - `"SIREN_OFF"` / `"RESET"`: Silences buzzer & resets display to `[SAFE]`.
    - `"PING"`: Returns connection pong packet.

---

## 5. SSD1306 OLED Display Layouts

### 5.1 Normal Monitoring Mode (`[SAFE]`)
```
+------------------------+
|      RAKSHA IoT        |
|------------------------|
|        [SAFE]          |
| BLE: LINKED  MIC: ARMED|
+------------------------+
```

### 5.2 Outbound Trigger Mode (`[SOS SENT]`)
```
+------------------------+
|       EMERGENCY        |
|------------------------|
|       [SOS SENT]       |
|  SRC: SCREAM DETECTED  |
+------------------------+
```

### 5.3 Inbound Mesh Threat Mode (`[REMOTE MESH SOS]`)
```
+------------------------+
|       MESH ALERT       |
|------------------------|
|  >> PEER IN DANGER <<  |
| Siren Deterrent ACTIVE |
+------------------------+
```

### 5.4 Mesh Moderator & Hop Forwarding Mode (`[MESH RELAY]`)
```
+------------------------+
|      MESH RELAY        |
|------------------------|
|   >> HOPPED AHEAD <<   |
| ID: ALT_C912D450       |
| Hops: 2 | PHONE_MESH   |
+------------------------+
```

---

## 6. Dual-Mode Mesh: Initiator & Moderator Architecture

The Raksha IoT Node functions concurrently as both an **Initiator** and an autonomous RF **Moderator (Relay Hop)**:

```
[ Victim Node A ] ────(ESP-NOW Hop 1: 200m)────> [ Moderator Node B ] ────(ESP-NOW Hop 2)────> [ Rescuer Node C ]
 (Initiator: Button)                                (Relays & Buzzes)                                 │
         │                                                  │                                          │
    (BLE Link)                                         (BLE Link)                                  (BLE Link)
         ▼                                                  ▼                                          ▼
   [ Phone A ] ═══════════════(P2P Phone Mesh)═════════════> [ Phone B ] ══════════════════════════> [ Phone C ]
```

1. **Initiator Mode**:
   - Triggered via physical push button (GPIO 4) or acoustic scream interrupt (GPIO 18).
   - Generates unique ID (`ALT_<CHIP_ID>_<TIME>`).
   - Transmits BLE notification to paired phone app.
   - Broadcasts 41-byte binary packet `RakshaMeshPacket` over **ESP-NOW radio (`FF:FF:FF:FF:FF:FF`)** with $TTL = 3$ hops.

2. **Moderator (Relay Node) Mode**:
   - Constantly listens on ESP-NOW broadcast channel without requiring Wi-Fi connection.
   - On packet reception:
     - **Deduplication**: Checks 16-slot circular ring cache. If packet is already seen or from self, it is immediately discarded.
     - **Siren & Display**: Activates local buzzer siren and OLED to notify nearby rescuers and bystanders.
     - **Hop Ahead**: If $TTL > 1$, decrements $TTL = TTL - 1$, inserts random jitter (15–40 ms) to avoid RF collision, and re-broadcasts packet over ESP-NOW to extend radio range by another 200m!
     - **Phone Bridge**: Forwards alert to paired smartphone via BLE characteristic `beb5483e` so the phone app can trigger emergency UI and relay over the Flutter Nearby mesh.

