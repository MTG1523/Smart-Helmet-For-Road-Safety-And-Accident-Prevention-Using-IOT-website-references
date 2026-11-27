import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../services/bluetooth_service.dart' as app_bt;

class BluetoothConnectScreen extends StatefulWidget {
  const BluetoothConnectScreen({Key? key}) : super(key: key);

  @override
  State<BluetoothConnectScreen> createState() => _BluetoothConnectScreenState();
}

class _BluetoothConnectScreenState extends State<BluetoothConnectScreen>
    with SingleTickerProviderStateMixin {
  final _bluetoothService = app_bt.BluetoothService();

  List<BluetoothDevice> _foundDevices = [];
  bool _isScanning = false;
  BluetoothDevice? _connectingDevice;
  String? _errorMessage;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _startScan();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _startScan() async {
    setState(() {
      _isScanning = true;
      _foundDevices = [];
      _errorMessage = null;
    });

    try {
      final devices = await _bluetoothService.scanForDevices();
      if (mounted) {
        setState(() {
          _foundDevices = devices;
          _isScanning = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Scan failed: ${e.toString()}';
          _isScanning = false;
        });
      }
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    setState(() {
      _connectingDevice = device;
      _errorMessage = null;
    });

    final success = await _bluetoothService.connectToDevice(device);

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 10),
              Text(
                  'Connected to ${device.platformName.isNotEmpty ? device.platformName : 'Device'}'),
            ],
          ),
          backgroundColor: Colors.green[700],
          duration: const Duration(seconds: 2),
        ),
      );
      // Pop back to home screen
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _connectingDevice = null;
        _errorMessage =
            'Could not connect to ${device.platformName.isNotEmpty ? device.platformName : 'device'}. Make sure it is powered on and nearby.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.grey[50],
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new,
              color: isDark ? Colors.white : Colors.black),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: Text(
          'Connect to Helmet',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          if (!_isScanning)
            TextButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Rescan'),
              onPressed: _startScan,
              style: TextButton.styleFrom(foregroundColor: Colors.blue),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          _buildHeader(isDark),
          Expanded(child: _buildBody(isDark)),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: Colors.blue.withOpacity(0.2),
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          // Animated Bluetooth Radar Icon
          ScaleTransition(
            scale: _isScanning ? _pulseAnim : const AlwaysStoppedAnimation(1.0),
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.blue.withOpacity(0.3),
                    Colors.transparent,
                  ],
                ),
                border: Border.all(
                  color: Colors.blue.withOpacity(0.5),
                  width: 2,
                ),
              ),
              child: const Icon(
                Icons.bluetooth_searching,
                color: Colors.blue,
                size: 44,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _isScanning
                ? 'Scanning for devices...'
                : 'Select your ESP32 device',
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (_isScanning) ...[
            const SizedBox(height: 12),
            const SizedBox(
              width: 200,
              child: LinearProgressIndicator(
                backgroundColor: Colors.white12,
                color: Colors.blue,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    if (_errorMessage != null) {
      return _buildError(isDark);
    }

    if (_isScanning) {
      return _buildScanningPlaceholder(isDark);
    }

    if (_foundDevices.isEmpty) {
      return _buildNoDevices(isDark);
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _foundDevices.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final device = _foundDevices[index];
        final isConnecting = _connectingDevice == device;
        final name = device.platformName.isNotEmpty
            ? device.platformName
            : 'Unknown Device';
        final isHelmet = name.toLowerCase().contains('helmet') ||
            name.toLowerCase().contains('esp32') ||
            name.toLowerCase().contains('smart');

        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          decoration: BoxDecoration(
            color: isDark ? Colors.grey[900] : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isHelmet
                  ? Colors.blue.withOpacity(0.6)
                  : Colors.white.withOpacity(0.08),
              width: isHelmet ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: isHelmet
                    ? Colors.blue.withOpacity(0.15)
                    : Colors.black.withOpacity(0.1),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            leading: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isHelmet
                    ? Colors.blue.withOpacity(0.15)
                    : Colors.grey.withOpacity(0.1),
              ),
              child: Icon(
                isHelmet ? Icons.sports_motorsports : Icons.bluetooth,
                color: isHelmet ? Colors.blue : Colors.grey,
                size: 24,
              ),
            ),
            title: Text(
              name,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontWeight: isHelmet ? FontWeight.bold : FontWeight.w500,
                fontSize: 16,
              ),
            ),
            subtitle: Text(
              isHelmet
                  ? '⭐ Recommended • ${device.remoteId}'
                  : device.remoteId.toString(),
              style: TextStyle(
                color: isHelmet ? Colors.blue : Colors.grey,
                fontSize: 12,
              ),
            ),
            trailing: isConnecting
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.blue,
                    ),
                  )
                : ElevatedButton(
                    onPressed: _connectingDevice == null
                        ? () => _connectToDevice(device)
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          isHelmet ? Colors.blue : Colors.grey[700],
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                    ),
                    child: const Text('Connect'),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildScanningPlaceholder(bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 4,
      itemBuilder: (_, __) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        height: 80,
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.grey[200],
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }

  Widget _buildNoDevices(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bluetooth_disabled,
                size: 72, color: isDark ? Colors.white24 : Colors.black26),
            const SizedBox(height: 20),
            Text(
              'No devices found',
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Make sure your ESP32 helmet is powered on and Bluetooth is enabled on your phone.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.white38 : Colors.black38,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: _startScan,
              icon: const Icon(Icons.refresh),
              label: const Text('Scan Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.redAccent),
            const SizedBox(height: 20),
            Text(
              'Connection Error',
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent, fontSize: 14),
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: _startScan,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
