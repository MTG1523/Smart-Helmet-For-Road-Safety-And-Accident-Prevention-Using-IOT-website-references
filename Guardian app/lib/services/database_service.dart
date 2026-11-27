import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/sensor_data.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  final _db = FirebaseFirestore.instance;

  // Throttle: save at most once every 5 seconds
  DateTime? _lastSave;
  static const _throttleSeconds = 5;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Save a sensor reading (throttled to every 5 seconds)
  Future<void> saveSensorReading(SensorData data) async {
    final uid = _uid;
    if (uid == null) return;
    if (!data.isConnected) return;

    final now = DateTime.now();
    if (_lastSave != null &&
        now.difference(_lastSave!).inSeconds < _throttleSeconds) {
      return; // Too soon, skip
    }
    _lastSave = now;

    try {
      await _db
          .collection('users')
          .doc(uid)
          .collection('sensor_readings')
          .add({
        'alcoholLevel': data.alcoholLevel,
        'tiltAngle': data.tiltAngle,
        'acceleration': data.acceleration,
        'crashDetected': data.crashDetected,
        'isHelmetWorn': data.isHelmetWorn,
        'latitude': data.latitude,
        'longitude': data.longitude,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Firestore write error: $e');
    }
  }

  /// Save a crash event immediately (no throttle)
  Future<void> saveCrashEvent(SensorData data) async {
    final uid = _uid;
    if (uid == null) return;

    try {
      await _db
          .collection('users')
          .doc(uid)
          .collection('crash_events')
          .add({
        'alcoholLevel': data.alcoholLevel,
        'tiltAngle': data.tiltAngle,
        'acceleration': data.acceleration,
        'isHelmetWorn': data.isHelmetWorn,
        'latitude': data.latitude,
        'longitude': data.longitude,
        'timestamp': FieldValue.serverTimestamp(),
      });
      print('Crash event saved to Firestore');
    } catch (e) {
      print('Firestore crash write error: $e');
    }
  }

  /// Get recent sensor readings for the current user
  Stream<QuerySnapshot> getSensorReadings({int limit = 50}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();

    return _db
        .collection('users')
        .doc(uid)
        .collection('sensor_readings')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots();
  }

  /// Get crash events for the current user
  Stream<QuerySnapshot> getCrashEvents({int limit = 20}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();

    return _db
        .collection('users')
        .doc(uid)
        .collection('crash_events')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots();
  }
}
