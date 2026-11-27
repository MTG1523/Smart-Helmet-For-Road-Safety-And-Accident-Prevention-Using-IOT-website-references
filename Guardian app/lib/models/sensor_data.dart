class SensorData {
  final bool isConnected;
  final bool isHelmetWorn; // from IR sensor on helmet
  final int alcoholLevel;
  final int tiltAngle; // in degrees (0-90)
  final double acceleration; // raw MPU magnitude
  final bool crashDetected;
  final double? latitude;
  final double? longitude;
  final DateTime timestamp;

  SensorData({
    required this.isConnected,
    required this.isHelmetWorn,
    required this.alcoholLevel,
    required this.tiltAngle,
    required this.acceleration,
    required this.crashDetected,
    this.latitude,
    this.longitude,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  // Parse CSV data: "C,alcoholLevel,tiltAngle,acceleration,crashDetected,helmetWorn"
  factory SensorData.fromCsv(String csv) {
    final parts = csv.split(',');
    if (parts.length < 5) {
      throw FormatException('Invalid CSV format: $csv');
    }

    return SensorData(
      isConnected: parts[0].trim() == 'C',
      alcoholLevel: int.parse(parts[1].trim()),
      tiltAngle: int.parse(parts[2].trim()),
      acceleration: double.parse(parts[3].trim()),
      crashDetected: parts[4].trim() == '1',
      // parts[5] is helmetWorn — default true if not sent (backward compat)
      isHelmetWorn: parts.length > 5 ? parts[5].trim() == '1' : true,
    );
  }

  // Default/disconnected state
  factory SensorData.disconnected() {
    return SensorData(
      isConnected: false,
      isHelmetWorn: false,
      alcoholLevel: 0,
      tiltAngle: 0,
      acceleration: 0.0,
      crashDetected: false,
    );
  }

  // Get alcohol status
  AlcoholStatus get alcoholStatus {
    if (alcoholLevel < 300) return AlcoholStatus.safe;
    if (alcoholLevel < 800) return AlcoholStatus.warning;
    return AlcoholStatus.danger;
  }

  // Check if tilt is critical (> 45 degrees)
  bool get isTiltCritical => tiltAngle > 45;

  // Check if acceleration indicates crash
  bool get isAccelerationCritical => acceleration >= 12000.0;

  // Create a copy with updated GPS coordinates
  SensorData copyWith({
    bool? isConnected,
    bool? isHelmetWorn,
    int? alcoholLevel,
    int? tiltAngle,
    double? acceleration,
    bool? crashDetected,
    double? latitude,
    double? longitude,
  }) {
    return SensorData(
      isConnected: isConnected ?? this.isConnected,
      isHelmetWorn: isHelmetWorn ?? this.isHelmetWorn,
      alcoholLevel: alcoholLevel ?? this.alcoholLevel,
      tiltAngle: tiltAngle ?? this.tiltAngle,
      acceleration: acceleration ?? this.acceleration,
      crashDetected: crashDetected ?? this.crashDetected,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      timestamp: DateTime.now(),
    );
  }
}

enum AlcoholStatus {
  safe,
  warning,
  danger,
}
