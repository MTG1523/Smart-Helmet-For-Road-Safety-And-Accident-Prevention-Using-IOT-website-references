import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as latlng;
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:async';
import '../models/sensor_data.dart';
import '../services/bluetooth_service.dart';
import '../services/emergency_service.dart';
import '../services/database_service.dart';
import '../widgets/alcohol_gauge.dart';
import '../widgets/tilt_monitor.dart';
import '../widgets/acceleration_monitor.dart';
import '../widgets/status_card.dart';
import '../widgets/activity_log.dart';
import '../dialogs/crash_alert_dialog.dart';
import 'settings_screen.dart';
import 'sensor_detail_screen.dart';
import 'bluetooth_connect_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _bluetoothService = BluetoothService();
  final _emergencyService = EmergencyService();
  final _databaseService = DatabaseService();

  SensorData _currentData = SensorData.disconnected();
  final List<LogEntry> _logEntries = [];

  StreamSubscription? _dataSubscription;
  StreamSubscription? _crashSubscription;
  StreamSubscription<Position>? _positionSubscription;
  double _accelerationThreshold = 8000.0;

  // Live Location State
  Position? _currentPosition;
  final MapController _mapController = MapController();

  // Historical data for charts (last 30 readings)
  final List<double> _alcoholHistory = [];
  final List<double> _tiltHistory = [];
  final List<double> _accelerationHistory = [];

  // Simulated states for helmet, wear, and ignition
  bool _helmetConnected = false;
  bool _helmetWorn = false;
  bool _ignitionUnlocked = false;

  DateTime? _crashLockExpiry;
  Timer? _lockTimer;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    // Request notification permissions for the background service
    await Permission.notification.request();

    // Request location permissions
    await _initLocation();

    // Load thresholds
    final thresholds = await _emergencyService.getThresholds();
    if (mounted) {
      setState(() {
        _accelerationThreshold = thresholds['acceleration_threshold'];
      });
    }
    // Wait for real BLE connection via Bluetooth screen
    _addLog('System ready — connect your helmet via Bluetooth', LogLevel.info);

    // Listen for live location updates
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10, // Update every 10 meters
      ),
    ).listen((Position position) {
      if (mounted) {
        setState(() {
          _currentPosition = position;
        });
        // Smoothly pan map to new location
        _mapController.move(
          latlng.LatLng(position.latitude, position.longitude),
          _mapController.camera.zoom,
        );
      }
    });

    // Listen to sensor data
    _dataSubscription = _bluetoothService.dataStream.listen((data) {
      setState(() {
        _currentData = data;
        _helmetConnected = data.isConnected;

        // Update historical data
        _alcoholHistory.add(data.alcoholLevel.toDouble());
        _tiltHistory.add(data.tiltAngle.toDouble());
        _accelerationHistory.add(data.acceleration);

        // Keep only last 30 readings
        if (_alcoholHistory.length > 30) _alcoholHistory.removeAt(0);
        if (_tiltHistory.length > 30) _tiltHistory.removeAt(0);
        if (_accelerationHistory.length > 30) _accelerationHistory.removeAt(0);

        // Use real helmet worn state from IR sensor
        _helmetWorn = data.isHelmetWorn;

        // Ignition logic: check helmet, alcohol, AND post-crash lock
        bool isLockedByCrash = _crashLockExpiry != null &&
            DateTime.now().isBefore(_crashLockExpiry!);

        _ignitionUnlocked =
            _helmetWorn && data.alcoholLevel < 800 && !isLockedByCrash;
      });

      // Log important events
      if (data.alcoholStatus == AlcoholStatus.warning &&
          _currentData.alcoholStatus != AlcoholStatus.warning) {
        _addLog(
            'Warning: Alcohol level ${data.alcoholLevel}ppm', LogLevel.warning);
      }

      if (data.alcoholStatus == AlcoholStatus.danger &&
          _currentData.alcoholStatus != AlcoholStatus.danger) {
        _addLog('DANGER: High alcohol detected!', LogLevel.error);
      }

      if (data.isAccelerationCritical) {
        _addLog(
            'Critical acceleration: ${data.acceleration.toStringAsFixed(0)} m/s²',
            LogLevel.warning);
      }

      // Attach live GPS data directly into our SensorData object!
      final enrichedData = data.copyWith(
        latitude: _currentPosition?.latitude,
        longitude: _currentPosition?.longitude,
      );

      // Check for crash using the enriched data
      if (enrichedData.crashDetected && enrichedData.acceleration >= _accelerationThreshold) {
        _databaseService.saveCrashEvent(enrichedData); // Save crash automatically with GPS
        _handleCrashDetection();
      }

      // Save sensor reading to Firestore (throttled to every 5s)
      _databaseService.saveSensorReading(enrichedData);

    });

    // Listen to crash alerts
    _crashSubscription = _emergencyService.crashAlertStream.listen((isActive) {
      if (isActive) {
        _showCrashAlert();
      }
    });
  }

  Future<void> _initLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _addLog('Location services are disabled.', LogLevel.error);
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        _addLog('Location permissions are denied.', LogLevel.error);
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      _addLog('Location permissions are permanently denied.', LogLevel.error);
      return;
    }

    // Get initial position immediately
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (mounted) {
        setState(() => _currentPosition = position);
      }
    } catch (e) {
      print('Error getting initial location: $e');
    }
  }

  void _addLog(String message, LogLevel level) {
    setState(() {
      _logEntries.add(LogEntry(message: message, level: level));
      // Keep only last 100 entries
      if (_logEntries.length > 100) {
        _logEntries.removeAt(0);
      }
    });
  }

  void _handleCrashDetection() {
    _addLog('CRASH DETECTED! Ignition disabled.', LogLevel.error);

    setState(() {
      _crashLockExpiry = DateTime.now().add(const Duration(seconds: 20));
      _ignitionUnlocked = false; // Lock immediately
    });

    _lockTimer?.cancel();
    _lockTimer = Timer(const Duration(seconds: 20), () {
      if (mounted) {
        setState(() {
          _crashLockExpiry = null;
          // Ignition state will auto-resolve on next BLE read
          _addLog('Crash lock expired. Ignition restored.', LogLevel.info);
        });
      }
    });

    _emergencyService.triggerCrashDetection(
      _currentPosition?.latitude ?? 0,
      _currentPosition?.longitude ?? 0,
    );
  }

  void _showCrashAlert() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => CrashAlertDialog(
        onCancel: () {
          _emergencyService.cancelCrashAlert();
          _addLog('Crash alert cancelled', LogLevel.success);
        },
        onTimeout: () {
          _addLog('Emergency services contacted', LogLevel.error);
        },
      ),
    );
  }


  Future<void> _triggerManualSOS() async {
    await _emergencyService.triggerManualSOS(
      _currentPosition?.latitude ?? 0,
      _currentPosition?.longitude ?? 0,
    );
    _addLog('Manual SOS triggered', LogLevel.error);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Emergency SOS Activated!'),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _openSensorDetail(String sensorName) {
    // Get sensor-specific data
    String currentValue;
    String unit;
    Color accentColor;
    List<double> historicalData;
    List<String> filteredLog;

    switch (sensorName) {
      case 'Alcohol Monitor':
        currentValue = _currentData.alcoholLevel.toString();
        unit = 'ppm';
        accentColor = _currentData.alcoholStatus == AlcoholStatus.danger
            ? Colors.red
            : _currentData.alcoholStatus == AlcoholStatus.warning
                ? Colors.amber
                : Colors.green;
        historicalData = _alcoholHistory.isNotEmpty
            ? List.from(_alcoholHistory)
            : [0, 0, 0, 0, 0];
        filteredLog = _logEntries
            .where((e) => e.message.toLowerCase().contains('alcohol'))
            .map((e) => e.message)
            .toList();
        break;
      case 'Tilt Monitor':
        currentValue = _currentData.tiltAngle.toString();
        unit = 'degrees';
        accentColor = _currentData.isTiltCritical ? Colors.red : Colors.blue;
        historicalData =
            _tiltHistory.isNotEmpty ? List.from(_tiltHistory) : [0, 0, 0, 0, 0];
        filteredLog = _logEntries
            .where((e) => e.message.toLowerCase().contains('tilt'))
            .map((e) => e.message)
            .toList();
        break;
      case 'Acceleration Monitor':
        currentValue = _currentData.acceleration.toStringAsFixed(0);
        unit = 'm/s²';
        accentColor =
            _currentData.isAccelerationCritical ? Colors.red : Colors.green;
        historicalData = _accelerationHistory.isNotEmpty
            ? List.from(_accelerationHistory)
            : [0, 0, 0, 0, 0];
        filteredLog = _logEntries
            .where((e) =>
                e.message.toLowerCase().contains('acceleration') ||
                e.message.toLowerCase().contains('crash'))
            .map((e) => e.message)
            .toList();
        break;
      default:
        return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SensorDetailScreen(
          sensorName: sensorName,
          currentValue: currentValue,
          unit: unit,
          accentColor: accentColor,
          historicalData: historicalData,
          activityLog: filteredLog,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _dataSubscription?.cancel();
    _crashSubscription?.cancel();
    _positionSubscription?.cancel();
    _lockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.grey[50],
      appBar: AppBar(
        title: Text(
          'Smart Helmet Guardian',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        elevation: 0,
        actions: [
          // Tappable connection status pill
          GestureDetector(
            onTap: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const BluetoothConnectScreen(),
                ),
              );
              if (result == true) {
                _addLog('Connected to ESP32 via Bluetooth', LogLevel.success);
              }
            },
            child: Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _currentData.isConnected
                    ? Colors.green.withOpacity(0.2)
                    : Colors.blue.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _currentData.isConnected ? Colors.green : Colors.blue,
                  width: 2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          _currentData.isConnected ? Colors.green : Colors.blue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _currentData.isConnected ? 'Connected' : 'Tap to Connect',
                    style: TextStyle(
                      color:
                          _currentData.isConnected ? Colors.green : Colors.blue,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Settings button
          IconButton(
            icon: Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_crashLockExpiry != null &&
                    DateTime.now().isBefore(_crashLockExpiry!))
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.2),
                      border: Border.all(color: Colors.red),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_clock, color: Colors.red),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'IGNITION LOCKED DUE TO CRASH',
                            style: TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '${_crashLockExpiry!.difference(DateTime.now()).inSeconds}s',
                          style: const TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                  ),

                // Critical Status Section
                _buildSectionTitle('Critical Status'),
                const SizedBox(height: 12),
                StatusCard(
                  label: 'Helmet Connection',
                  isActive: _helmetConnected,
                  icon: Icons.bluetooth_connected,
                  activeText: 'Connected',
                  inactiveText: 'Disconnected',
                ),
                const SizedBox(height: 10),
                StatusCard(
                  label: 'Wear Status',
                  isActive: _helmetWorn,
                  icon: Icons.sports_motorsports,
                  activeText: 'Worn',
                  inactiveText: 'Not Worn',
                ),
                const SizedBox(height: 10),
                StatusCard(
                  label: 'Ignition State',
                  isActive: _ignitionUnlocked,
                  icon: Icons.key,
                  activeText: 'Unlocked',
                  inactiveText: 'Locked',
                ),
                const SizedBox(height: 30),

                // Sensor Gauges Section
                _buildSectionTitle('Sensor Monitors'),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => _openSensorDetail('Alcohol Monitor'),
                  child: AlcoholGauge(
                    value: _currentData.alcoholLevel,
                    status: _currentData.alcoholStatus,
                  ),
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () => _openSensorDetail('Tilt Monitor'),
                  child: TiltMonitor(
                    tiltAngle: _currentData.tiltAngle,
                    isAlert: _currentData.isTiltCritical,
                  ),
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () => _openSensorDetail('Acceleration Monitor'),
                  child: AccelerationMonitor(
                    value: _currentData.acceleration,
                    threshold: _accelerationThreshold,
                  ),
                ),
                const SizedBox(height: 30),

                // Map Section
                _buildSectionTitle('Live Location'),
                const SizedBox(height: 12),
                Container(
                  height: 250,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: _helmetConnected
                          ? Colors.blue.withOpacity(0.3)
                          : Colors.grey.withOpacity(0.3),
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: _helmetConnected
                        // ── Connected: show map ──
                        ? FlutterMap(
                            mapController: _mapController,
                            options: MapOptions(
                              initialCenter: _currentPosition != null
                                  ? latlng.LatLng(
                                      _currentPosition!.latitude,
                                      _currentPosition!.longitude)
                                  : const latlng.LatLng(13.125661, 80.116277),
                              initialZoom: 17,
                              interactionOptions: const InteractionOptions(
                                flags: InteractiveFlag.all,
                              ),
                            ),
                            children: [
                              TileLayer(
                                urlTemplate:
                                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName: 'com.smarthelmet.guardian',
                              ),
                              if (_currentPosition != null)
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: latlng.LatLng(
                                        _currentPosition!.latitude,
                                        _currentPosition!.longitude,
                                      ),
                                      width: 50,
                                      height: 50,
                                      child: const Icon(
                                        Icons.location_on,
                                        color: Colors.red,
                                        size: 40,
                                      ),
                                    ),
                                  ],
                              ),
                            ],
                          )
                        // ── Disconnected: show placeholder ──
                        : Container(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.grey[900]
                                : Colors.grey[100],
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.bluetooth_disabled,
                                    size: 48,
                                    color: Colors.grey[500],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Connect to helmet to view location',
                                    style: TextStyle(
                                      color: Colors.grey[500],
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 30),

                // Activity Log Section
                _buildSectionTitle('Activity Log'),
                const SizedBox(height: 12),
                ActivityLog(entries: _logEntries),
                const SizedBox(height: 80), // Space for FAB
              ],
            ),
          ),

          // Floating SOS Button
          Positioned(
            bottom: 20,
            right: 20,
            child: FloatingActionButton.extended(
              onPressed: _triggerManualSOS,
              backgroundColor: Colors.red,
              icon: Icon(Icons.sos, size: 28),
              label: Text(
                'EMERGENCY SOS',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              elevation: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      title,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
        fontSize: 22,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
      ),
    );
  }
}
