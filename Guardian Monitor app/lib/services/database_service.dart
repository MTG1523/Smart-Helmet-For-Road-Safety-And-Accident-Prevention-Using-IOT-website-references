import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/sensor_data.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  final _db = FirebaseFirestore.instance;

  // The monitor uses the SAME logged-in UID as the rider to see the data
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Stream of the most recent sensor reading
  Stream<SensorData?> get latestSensorData {
    final uid = _uid;
    if (uid == null) return const Stream.empty();

    return _db
        .collection('users')
        .doc(uid)
        .collection('sensor_readings')
        .orderBy('timestamp', descending: true)
        .limit(1)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isEmpty) return null;
      final doc = snapshot.docs.first;
      final data = doc.data();
      final timestamp = (data['timestamp'] as Timestamp?)?.toDate();
      return SensorData.fromMap(data, timestamp: timestamp);
    });
  }

  /// Stream of new crashes
  Stream<SensorData> get crashStream {
    final uid = _uid;
    if (uid == null) return const Stream.empty();

    // Listen to new events added since we started listening
    final startTime = Timestamp.now();
    
    return _db
        .collection('users')
        .doc(uid)
        .collection('crash_events')
        .where('timestamp', isGreaterThan: startTime)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) {
      // Only emit if there's actually a new document
      if (snapshot.docs.isEmpty || snapshot.docChanges.isEmpty) {
        throw Exception('No real crash data'); // Filtered out below
      }
      
      // Get the first added document
      final change = snapshot.docChanges.firstWhere(
        (c) => c.type == DocumentChangeType.added,
        orElse: () => snapshot.docChanges.first,
      );
      
      final data = change.doc.data()!;
      final timestamp = (data['timestamp'] as Timestamp?)?.toDate();
      return SensorData.fromMap(data, timestamp: timestamp);
    }).handleError((_) {
      // Ignore the deliberate exception thrown above to filter empty snapshots
    });
  }
}
