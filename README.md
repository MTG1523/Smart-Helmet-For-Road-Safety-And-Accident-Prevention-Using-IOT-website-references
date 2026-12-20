# Smart Helmet for Road Safety and Accident Prevention Using IoT

A dual-ESP32 wireless ignition interlock and automated 4G LTE crash-dispatch system built by **Team Apex** (B.E. Computer Science & Engineering, SRM Easwari Engineering College, Chennai) for **Road Safety Hackathon 2027** (*Theme 2: Protecting Two-Wheeler Riders and Pedestrians*).

## Key Features
- **Helmet Wear Interlock:** Chin/head-mounted IR proximity sensor verifies helmet wear before unlocking the bike ignition relay over internet-free **ESP-NOW**.
- **Breath Alcohol Cutoff:** MQ-3 gas sensor triggers tiered OLED/LED alerts (Amber caution → Red lockout) and cuts ignition above the danger threshold.
- **"No Head, No Crash" Detection:** MPU6050 6-axis IMU detects high-G impacts only while the helmet is worn, preventing false alarms from accidental drops.
- **Automated 4G SOS Dispatch:** SIM A7672S 4G LTE module + NEO-6M GPS sends an emergency SMS with a clickable Google Maps location link and places an automated VoLTE call (after a 10-second false-alarm cancel window in the app).
- **Guardian Apps & Cloud Sync:** Real-time BLE telemetry to the Rider app, Firebase sync, and live caregiver tracking via **Guardian Monitor** and the web dashboard.

## Repository Structure
- `arduino code/` — ESP32 firmware for the Helmet Unit (transmitter) and Bike Dashboard Unit (receiver, relay interlock, OLED, GPS, 4G LTE, BLE)
- `Guardian app/` — Flutter rider companion app (BLE telemetry, 10s SOS cancel timer, emergency contact configuration)
- `Guardian Monitor app/` — Flutter caregiver tracking app (live status, tilt, alcohol, GPS map)
- `website/` — Guardian Web Monitor dashboard (HTML/CSS/JS + Firebase)

## Hardware Overview (Prototype BOM: ₹6,000)
- **Helmet Unit:** ESP32, IR Sensor (`GPIO 35`), MQ-3 Alcohol Sensor (`GPIO 34`), MPU6050 IMU (`GPIO 21/22`), 2S 18650 Li-Ion Pack + BMS + USB-C Boost Charger + LM2596
- **Bike Unit:** ESP32, 5V Ignition & Indicator Relays (`GPIO 13/14/27/32`), 1.3" SH1106 OLED, NEO-6M GPS (`GPIO 25/26`), SIM A7672S 4G LTE (`GPIO 16/17`), Dual LM2596 Buck Converters

## Team Apex
- **Mokaanth D** — Team Leader, IoT & Firmware
- **Madhan A T** — Hardware & Circuits
- **Lokesh Rana B** — Mobile App & Cloud
- **Mohammed Yusuf M** — Testing & Validation
