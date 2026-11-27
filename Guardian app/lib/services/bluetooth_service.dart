import 'dart:async';
import 'dart:math';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../models/sensor_data.dart';

class BluetoothService {
  static final BluetoothService _instance = BluetoothService._internal();
  factory BluetoothService() => _instance;
  BluetoothService._internal();

  final _dataController = StreamController<SensorData>.broadcast();
  Stream<SensorData> get dataStream => _dataController.stream;

  // UUIDs must match the ESP32 firmware exactly
  static const String _rxCharUuid = 'c0de0001-feed-4688-b7f5-ea07361b26a8';

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _dataCharacteristic;
  BluetoothCharacteristic? _rxCharacteristic; // Write-only char for sending data TO ESP32
  Timer? _reconnectTimer;
  Timer? _simulationTimer;

  bool _isSimulationMode = false; // Real BLE mode - connect via Bluetooth screen
  bool _isConnecting = false;

  // Start simulation mode for testing without hardware
  void startSimulation() {
    _isSimulationMode = true;
    _simulationTimer?.cancel();

    _simulationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final random = Random();

      // Simulate realistic sensor data
      final alcoholLevel = random.nextInt(1000);
      final tiltAngle = random.nextInt(91); // 0-90 degrees
      // Acceleration typically 0-5000, with occasional spikes
      final baseAcceleration = random.nextDouble() * 5000;
      // 2% chance of crash (acceleration >= 8000)
      final isCrash = random.nextInt(100) < 2;
      final acceleration =
          isCrash ? 8000.0 + random.nextDouble() * 2000 : baseAcceleration;

      final data = SensorData(
        isConnected: true,
        isHelmetWorn: random.nextBool(), // simulate helmet on/off
        alcoholLevel: alcoholLevel,
        tiltAngle: tiltAngle,
        acceleration: acceleration,
        crashDetected: isCrash,
        latitude: 28.6139 + (random.nextDouble() - 0.5) * 0.01,
        longitude: 77.2090 + (random.nextDouble() - 0.5) * 0.01,
      );

      _dataController.add(data);
    });
  }

  // Scan for ESP32 devices
  Future<List<BluetoothDevice>> scanForDevices() async {
    final devices = <BluetoothDevice>[];

    try {
      // Check if Bluetooth is available
      if (await FlutterBluePlus.isSupported == false) {
        throw Exception('Bluetooth not supported on this device');
      }

      // Start scanning
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 4));

      // Listen to scan results
      final subscription = FlutterBluePlus.scanResults.listen((results) {
        for (var result in results) {
          if (!devices.contains(result.device)) {
            devices.add(result.device);
          }
        }
      });

      await Future.delayed(const Duration(seconds: 4));
      await FlutterBluePlus.stopScan();
      await subscription.cancel();
    } catch (e) {
      print('Error scanning for devices: $e');
    }

    return devices;
  }

  // Connect to ESP32 device
  Future<bool> connectToDevice(BluetoothDevice device) async {
    if (_isConnecting) return false;
    _isConnecting = true;

    try {
      // Stop simulation mode
      _isSimulationMode = false;
      _simulationTimer?.cancel();

      // Connect to device
      await device.connect(timeout: const Duration(seconds: 10));
      _connectedDevice = device;

      // Discover services
      final services = await device.discoverServices();

      // Discover and store the relevant characteristics
      for (var service in services) {
        for (var characteristic in service.characteristics) {
          // TX: notify characteristic → receive sensor data from ESP32
          if (characteristic.properties.notify) {
            _dataCharacteristic = characteristic;

            await characteristic.setNotifyValue(true);
            characteristic.lastValueStream.listen((value) {
              if (value.isNotEmpty) {
                try {
                  final csvString = String.fromCharCodes(value);
                  final data = SensorData.fromCsv(csvString);
                  _dataController.add(data);
                } catch (e) {
                  print('Error parsing data: $e');
                }
              }
            });
          }

          // RX: write characteristic → send phone number to ESP32
          if (characteristic.characteristicUuid.toString().toLowerCase() ==
              _rxCharUuid) {
            _rxCharacteristic = characteristic;
          }
        }
      }

      // Setup auto-reconnect
      _setupAutoReconnect(device);

      _isConnecting = false;
      return true;
    } catch (e) {
      print('Error connecting to device: $e');
      _isConnecting = false;
      // Stay disconnected - user can try reconnecting
      _dataController.add(SensorData.disconnected());
      return false;
    }
  }

  // Setup auto-reconnect logic
  void _setupAutoReconnect(BluetoothDevice device) {
    device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _dataController.add(SensorData.disconnected());

        // Try to reconnect after 10 seconds
        _reconnectTimer?.cancel();
        _reconnectTimer = Timer(const Duration(seconds: 10), () {
          connectToDevice(device);
        });
      }
    });
  }

  // Send phone number to ESP32 over BLE (writes to the RX characteristic)
  Future<bool> sendPhoneNumberToDevice(String phoneNumber) async {
    if (_isSimulationMode || _rxCharacteristic == null) {
      print('BLE write skipped: simulation=$_isSimulationMode, rxChar=${_rxCharacteristic != null}');
      return false;
    }
    try {
      final bytes = phoneNumber.codeUnits;
      await _rxCharacteristic!.write(bytes, withoutResponse: false);
      print('Phone number sent to ESP32: $phoneNumber');
      return true;
    } catch (e) {
      print('Error sending phone number: $e');
      return false;
    }
  }

  // Disconnect from device
  Future<void> disconnect() async {
    _reconnectTimer?.cancel();
    _simulationTimer?.cancel();

    if (_connectedDevice != null) {
      await _connectedDevice!.disconnect();
      _connectedDevice = null;
      _dataCharacteristic = null;
      _rxCharacteristic = null;
    }

    _dataController.add(SensorData.disconnected());
  }

  // Check if in simulation mode
  bool get isSimulationMode => _isSimulationMode;

  // Get connected device name (empty string if not connected or in simulation)
  String get connectedDeviceName {
    if (_isSimulationMode || _connectedDevice == null) return '';
    final name = _connectedDevice!.platformName;
    return name.isNotEmpty ? name : _connectedDevice!.remoteId.toString();
  }

  void dispose() {
    _reconnectTimer?.cancel();
    _simulationTimer?.cancel();
    _dataController.close();
  }
}
