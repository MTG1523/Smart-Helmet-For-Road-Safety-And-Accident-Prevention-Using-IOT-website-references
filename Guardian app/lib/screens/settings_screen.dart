import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/bluetooth_service.dart' as ble;
import '../services/emergency_service.dart';
import '../services/theme_service.dart';
import '../services/auth_service.dart';
import '../main.dart';
import 'package:package_info_plus/package_info_plus.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _emergencyService = EmergencyService();
  final _themeService = ThemeService();
  final _bluetoothService = ble.BluetoothService();
  final _phoneController = TextEditingController();

  double _alcoholThreshold = 300;
  double _accelerationThreshold = 8000.0;
  bool _isDarkMode = true;
  bool _isLoading = true;
  bool _isSendingToDevice = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final contact = await _emergencyService.getEmergencyContact();
    final thresholds = await _emergencyService.getThresholds();
    final isDark = await _themeService.getThemeMode();

    setState(() {
      _phoneController.text = contact;
      _alcoholThreshold = thresholds['alcohol_threshold'].toDouble();
      _accelerationThreshold = thresholds['acceleration_threshold'];
      _isDarkMode = isDark;
      _isLoading = false;
    });
  }

  Future<void> _saveSettings() async {
    await _emergencyService.saveEmergencyContact(_phoneController.text);
    await _emergencyService.saveThresholds(
      alcoholThreshold: _alcoholThreshold.toInt(),
      accelerationThreshold: _accelerationThreshold,
    );
    await _themeService.setThemeMode(_isDarkMode);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Settings saved successfully'),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _sendNumberToDevice() async {
    final number = _phoneController.text.trim();

    // Basic validation
    if (!number.startsWith('+') || number.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid number starting with + (e.g. +91xxxxxxxxxx)'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Check connection before trying
    if (_bluetoothService.isSimulationMode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Not connected to helmet. Connect via BLE first.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSendingToDevice = true);

    final success = await _bluetoothService.sendPhoneNumberToDevice(number);

    if (!mounted) return;
    setState(() => _isSendingToDevice = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? '✅ Number sent to helmet! It will be saved on the device.'
              : '❌ Failed to send. Check BLE connection and try again.',
        ),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  Future<void> _toggleTheme(bool value) async {
    setState(() {
      _isDarkMode = value;
    });
    await _themeService.setThemeMode(value);

    // Update app theme instantly using global key
    appKey.currentState?.updateTheme(value);

    // Show confirmation
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Theme updated to ${value ? 'dark' : 'light'} mode'),
        backgroundColor: Colors.blue,
        duration: Duration(seconds: 1),
      ),
    );
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Settings'),
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Account Section
          _buildSectionTitle('Account'),
          const SizedBox(height: 10),
          _buildCard(
            isDark: isDark,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: isDark ? Colors.grey[700] : Colors.grey[300],
                  backgroundImage: AuthService().currentUser?.photoURL != null
                      ? NetworkImage(AuthService().currentUser!.photoURL!)
                      : null,
                  child: AuthService().currentUser?.photoURL == null
                      ? Icon(Icons.person, size: 26, color: isDark ? Colors.white54 : Colors.black54)
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AuthService().currentUser?.displayName ?? 'Rider',
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AuthService().currentUser?.email ?? 'Not logged in',
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // Emergency Contact Section
          _buildSectionTitle('Emergency Contact'),
          const SizedBox(height: 10),
          _buildCard(
            isDark: isDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Phone Number',
                  style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.black54,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    hintText: '+1234567890',
                    hintStyle: TextStyle(color: isDark ? Colors.white30 : Colors.black38),
                    filled: true,
                    fillColor: isDark ? Colors.grey[800] : Colors.grey[100],
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    prefixIcon: Icon(Icons.phone, color: Colors.blue),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'This number will be called/texted in case of emergency.',
                  style: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),
                // ── Send to Helmet button ──────────────────────────────
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSendingToDevice ? null : _sendNumberToDevice,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1565C0),
                      disabledBackgroundColor: Colors.grey[700],
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: _isSendingToDevice
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.bluetooth_searching,
                            color: Colors.white),
                    label: Text(
                      _isSendingToDevice ? 'Sending...' : 'Send to Helmet via BLE',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Updates the number stored on the helmet unit. Requires an active BLE connection.',
                  style: TextStyle(
                    color: isDark ? Colors.white24 : Colors.black26,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // Thresholds Section
          _buildSectionTitle('Safety Thresholds'),
          const SizedBox(height: 10),

          // Alcohol Threshold
          _buildCard(
            isDark: isDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Alcohol Threshold',
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '${_alcoholThreshold.toInt()} ppm',
                      style: TextStyle(
                        color: Colors.amber,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Slider(
                  value: _alcoholThreshold,
                  min: 100,
                  max: 1000,
                  divisions: 90,
                  activeColor: Colors.amber,
                  inactiveColor: isDark ? Colors.grey[700] : Colors.grey[300],
                  onChanged: (value) {
                    setState(() {
                      _alcoholThreshold = value;
                    });
                  },
                ),
                Text(
                  'Default: 300 ppm',
                  style: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),

          // Acceleration Threshold
          _buildCard(
            isDark: isDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'Crash Acceleration Threshold',
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${_accelerationThreshold.toStringAsFixed(0)} m/s²',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Slider(
                  value: _accelerationThreshold,
                  min: 5000.0,
                  max: 10000.0,
                  divisions: 50,
                  activeColor: Colors.red,
                  inactiveColor: isDark ? Colors.grey[700] : Colors.grey[300],
                  onChanged: (value) {
                    setState(() {
                      _accelerationThreshold = value;
                    });
                  },
                ),
                Text(
                  'Default: 8000 m/s² (crash detection)',
                  style: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // Appearance Section
          _buildSectionTitle('Appearance'),
          const SizedBox(height: 10),
          _buildCard(
            isDark: isDark,
            child: SwitchListTile(
              title: Text(
                'Dark Mode',
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                _isDarkMode ? 'Dark theme enabled' : 'Light theme enabled',
                style: TextStyle(
                  color: isDark ? Colors.white60 : Colors.black54,
                  fontSize: 12,
                ),
              ),
              secondary: Icon(
                _isDarkMode ? Icons.dark_mode : Icons.light_mode,
                color: _isDarkMode ? Colors.blueGrey : Colors.orange,
              ),
              value: _isDarkMode,
              onChanged: _toggleTheme,
              activeColor: Colors.blue,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 30),

          // App Info Section
          _buildSectionTitle('About'),
          const SizedBox(height: 10),
          _buildCard(
            isDark: isDark,
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) {
                final versionText = snapshot.hasData
                    ? 'Version ${snapshot.data!.version}'
                    : 'Loading version...';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.info_outline, color: isDark ? Colors.white70 : Colors.black54),
                  title: Text(
                    'App Version',
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    versionText,
                    style: TextStyle(
                      color: isDark ? Colors.white60 : Colors.black54,
                      fontSize: 14,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 40),

          // Save Button
          ElevatedButton.icon(
            onPressed: _saveSettings,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 5,
            ),
            icon: const Icon(Icons.save_rounded, color: Colors.white),
            label: const Text(
              'Save Settings',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Sign Out Button
          ElevatedButton.icon(
            onPressed: () async {
              await AuthService().signOut();
              if (context.mounted) Navigator.of(context).pop();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red[800],
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 3,
            ),
            icon: const Icon(Icons.logout, color: Colors.white),
            label: const Text(
              'Sign Out',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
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
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildCard({required Widget child, required bool isDark}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.1)
              : Colors.black.withOpacity(0.08),
          width: 1,
        ),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: child,
    );
  }
}
