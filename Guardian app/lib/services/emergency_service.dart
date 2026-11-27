import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class EmergencyService {
  static final EmergencyService _instance = EmergencyService._internal();
  factory EmergencyService() => _instance;
  EmergencyService._internal();

  final _crashAlertController = StreamController<bool>.broadcast();
  Stream<bool> get crashAlertStream => _crashAlertController.stream;

  Timer? _crashTimer;
  bool _isCrashAlertActive = false;

  // Trigger crash detection
  void triggerCrashDetection(double latitude, double longitude) {
    if (_isCrashAlertActive) return;

    _isCrashAlertActive = true;
    _crashAlertController.add(true);

    // Start 10-second countdown
    _crashTimer = Timer(const Duration(seconds: 10), () {
      // If not cancelled, send emergency alert
      _sendEmergencyAlert(latitude, longitude);
      _isCrashAlertActive = false;
      _crashAlertController.add(false);
    });
  }

  // Cancel crash alert (false alarm)
  void cancelCrashAlert() {
    _crashTimer?.cancel();
    _isCrashAlertActive = false;
    _crashAlertController.add(false);
  }

  // Manual SOS trigger
  Future<void> triggerManualSOS(double latitude, double longitude) async {
    await _sendEmergencyAlert(latitude, longitude);
  }

  // Send emergency alert via SMS and call
  Future<void> _sendEmergencyAlert(double latitude, double longitude) async {
    final prefs = await SharedPreferences.getInstance();
    final emergencyContact = prefs.getString('emergency_contact') ?? '';

    if (emergencyContact.isEmpty) {
      print('No emergency contact configured');
      return;
    }

    // Create emergency message
    final message = 'EMERGENCY! Crash detected at location: '
        'https://maps.google.com/?q=$latitude,$longitude';

    // Send SMS
    await _sendSMS(emergencyContact, message);

    // Make emergency call
    await _makeCall(emergencyContact);
  }

  // Send SMS
  Future<void> _sendSMS(String phoneNumber, String message) async {
    final uri = Uri(
      scheme: 'sms',
      path: phoneNumber,
      queryParameters: {'body': message},
    );

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (e) {
      print('Error sending SMS: $e');
    }
  }

  // Make phone call
  Future<void> _makeCall(String phoneNumber) async {
    final uri = Uri(scheme: 'tel', path: phoneNumber);

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (e) {
      print('Error making call: $e');
    }
  }

  // Save emergency contact
  Future<void> saveEmergencyContact(String phoneNumber) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('emergency_contact', phoneNumber);
  }

  // Get emergency contact
  Future<String> getEmergencyContact() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('emergency_contact') ?? '';
  }

  // Save thresholds
  Future<void> saveThresholds({
    required int alcoholThreshold,
    required double accelerationThreshold,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('alcohol_threshold', alcoholThreshold);
    await prefs.setDouble('acceleration_threshold', accelerationThreshold);
  }

  // Get thresholds
  Future<Map<String, dynamic>> getThresholds() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'alcohol_threshold': prefs.getInt('alcohol_threshold') ?? 300,
      'acceleration_threshold':
          prefs.getDouble('acceleration_threshold') ?? 8000.0,
    };
  }

  bool get isCrashAlertActive => _isCrashAlertActive;

  void dispose() {
    _crashTimer?.cancel();
    _crashAlertController.close();
  }
}
