class SensorData {
  final double alcoholLevel;
  final double tiltAngle;
  final double acceleration;
  final bool crashDetected;
  final bool isHelmetWorn;
  final double? latitude;
  final double? longitude;
  final DateTime? timestamp;

  SensorData({
    required this.alcoholLevel,
    required this.tiltAngle,
    required this.acceleration,
    required this.crashDetected,
    required this.isHelmetWorn,
    this.latitude,
    this.longitude,
    this.timestamp,
  });

  factory SensorData.fromMap(Map<String, dynamic> map, {DateTime? timestamp}) {
    return SensorData(
      alcoholLevel: (map['alcoholLevel'] ?? 0.0).toDouble(),
      tiltAngle: (map['tiltAngle'] ?? 0.0).toDouble(),
      acceleration: (map['acceleration'] ?? 0.0).toDouble(),
      crashDetected: map['crashDetected'] ?? false,
      isHelmetWorn: map['isHelmetWorn'] ?? false,
      latitude: map['latitude'] != null ? (map['latitude'] as num).toDouble() : null,
      longitude: map['longitude'] != null ? (map['longitude'] as num).toDouble() : null,
      timestamp: timestamp,
    );
  }

  // Derived properties for UI
  bool get isAlcoholHigh => alcoholLevel >= 300;
  bool get isAccelerationHigh => acceleration >= 8000;
  bool get isTiltHigh => tiltAngle > 45;
}
