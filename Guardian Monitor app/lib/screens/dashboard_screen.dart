import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/sensor_data.dart';
import '../services/database_service.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'dart:async';
import 'package:package_info_plus/package_info_plus.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({Key? key}) : super(key: key);

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _dbService = DatabaseService();
  final _authService = AuthService();
  StreamSubscription? _crashSub;

  @override
  void initState() {
    super.initState();
    _listenForCrashes();
  }

  void _listenForCrashes() {
    _crashSub = _dbService.crashStream.listen((crashData) {
      _showCrashAlert(crashData);
    });
  }

  void _showCrashAlert(SensorData data) {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.red[900],
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: Colors.white, size: 32),
            const SizedBox(width: 12),
            Text(
              'CRASH DETECTED',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
        content: Text(
          'A crash event has been recorded for the rider. Please attempt to contact them immediately.',
          style: GoogleFonts.poppins(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'DISMISS',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _crashSub?.cancel();
    super.dispose();
  }

  void _signOut() async {
    await _authService.signOut();
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text(
          'Guardian Monitor',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.indigo[800],
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white),
            onPressed: _signOut,
          )
        ],
      ),
      body: StreamBuilder<SensorData?>(
        stream: _dbService.latestSensorData,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final data = snapshot.data;

          if (data == null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.satellite_alt_outlined,
                      size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    'Waiting for rider data...',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            );
          }

          final timeFormat = DateFormat('h:mm:ss a');
          final String timeStr = data.timestamp != null
              ? timeFormat.format(data.timestamp!)
              : 'Unknown time';

          return RefreshIndicator(
             onRefresh: () async {},
             child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildLastUpdatedCard(timeStr),
                const SizedBox(height: 16),
                _buildStatusGrid(data),
                const SizedBox(height: 16),
                _buildLiveMap(data), // Replaced placeholder with live map
                const SizedBox(height: 16),
                _buildAppVersion(),
              ],
             ),
          );
        },
      ),
    );
  }

  Widget _buildLastUpdatedCard(String timeStr) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.green,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Live Connection',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 24.0),
            child: Text(
              'Updated: $timeStr',
              style: GoogleFonts.poppins(
                color: Colors.grey[600],
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusGrid(SensorData data) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      childAspectRatio: 1.2,
      children: [
        _buildMetricCard(
          title: 'Helmet Status',
          value: data.isHelmetWorn ? 'WORN' : 'REMOVED',
          icon: Icons.sports_motorsports,
          iconColor: data.isHelmetWorn ? Colors.green : Colors.orange,
          isAlert: !data.isHelmetWorn,
        ),
        _buildMetricCard(
          title: 'Alcohol Level',
          value: '${data.alcoholLevel.toInt()} ppm',
          icon: Icons.local_bar,
          iconColor: data.isAlcoholHigh ? Colors.red : Colors.blue,
          isAlert: data.isAlcoholHigh,
        ),
        _buildMetricCard(
          title: 'Speed/Accel',
          value: '${data.acceleration.toInt()} m/s²',
          icon: Icons.speed,
          iconColor: data.isAccelerationHigh ? Colors.red : Colors.purple,
          isAlert: data.isAccelerationHigh,
        ),
        _buildMetricCard(
          title: 'Tilt Angle',
          value: '${data.tiltAngle.toInt()}°',
          icon: Icons.screen_rotation,
          iconColor: data.isTiltHigh ? Colors.red : Colors.teal,
          isAlert: data.isTiltHigh,
        ),
      ],
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
    required bool isAlert,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isAlert ? Colors.red.withOpacity(0.05) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAlert ? Colors.red.withOpacity(0.5) : Colors.transparent,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: Colors.grey[700],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: isAlert ? Colors.red[700] : Colors.black87,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveMap(SensorData data) {
    final hasLocation = data.latitude != null && data.longitude != null;
    final centerPos = hasLocation
        ? LatLng(data.latitude!, data.longitude!)
        : const LatLng(13.125661, 80.116277); // Fallback exactly like rider app

    return Container(
      height: 250,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: centerPos,
              initialZoom: 15.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.smarthelmet.monitor_app',
              ),
              if (hasLocation)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: centerPos,
                      width: 40,
                      height: 40,
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.red,
                        size: 40,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          // Gradient overlay at the top to make text readable
          Container(
            height: 60,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withOpacity(0.6),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 16,
            child: Row(
              children: [
                const Icon(Icons.satellite_alt, color: Colors.white, size: 16),
                const SizedBox(width: 8),
                Text(
                  'Live GPS Location',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppVersion() {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        return Center(
          child: Text(
            'App Version: ${snapshot.data!.version}',
            style: GoogleFonts.poppins(
              color: Colors.grey[500],
              fontSize: 12,
            ),
          ),
        );
      },
    );
  }
}
