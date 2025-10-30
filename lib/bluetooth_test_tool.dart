import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class BluetoothTestTool extends StatefulWidget {
  @override
  _BluetoothTestToolState createState() => _BluetoothTestToolState();
}

class _BluetoothTestToolState extends State<BluetoothTestTool> {
  List<ScanResult> scanResults = [];
  bool isScanning = false;
  bool showUnknownDevices = false;
  BluetoothAdapterState adapterState = BluetoothAdapterState.unknown;
  StreamSubscription<List<ScanResult>>? scanSubscription;
  StreamSubscription<BluetoothAdapterState>? adapterSubscription;
  
  // Connected devices tracking
  List<BluetoothDevice> connectedDevices = [];
  bool hasEvenG1Connected = false;

  @override
  void initState() {
    super.initState();
    _initBluetooth();
  }

  @override
  void dispose() {
    scanSubscription?.cancel();
    adapterSubscription?.cancel();
    
    // Disconnect all connected devices to prevent memory leaks
    for (var device in connectedDevices) {
      try {
        device.disconnect();
      } catch (e) {
        print('Error disconnecting device: $e');
      }
    }
    
    super.dispose();
  }

  void _initBluetooth() async {
    // Listen to adapter state changes
    adapterSubscription = FlutterBluePlus.adapterState.listen((state) {
      setState(() {
        adapterState = state;
      });
    });

    // Get initial adapter state
    adapterState = await FlutterBluePlus.adapterState.first;
    setState(() {});
  }

  void _startScan() async {
    if (adapterState != BluetoothAdapterState.on) {
      _showSnackBar('Bluetooth is not enabled');
      return;
    }

    setState(() {
      isScanning = true;
      scanResults.clear();
    });

    try {
      // Start scanning
      await FlutterBluePlus.startScan(
        timeout: Duration(seconds: 10),
        androidUsesFineLocation: false,
      );

      // Listen to scan results
      scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        setState(() {
          scanResults = results;
        });
      });

      // Wait for scan to complete
      await FlutterBluePlus.isScanning.where((scanning) => !scanning).first;
      
      setState(() {
        isScanning = false;
      });
    } catch (e) {
      print('Error starting scan: $e');
      setState(() {
        isScanning = false;
      });
      _showSnackBar('Error starting scan: $e');
    }
  }

  void _stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
      setState(() {
        isScanning = false;
      });
    } catch (e) {
      print('Error stopping scan: $e');
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  List<ScanResult> _getFilteredResults() {
    if (showUnknownDevices) {
      return scanResults;
    } else {
      return scanResults.where((result) {
        final name = result.device.platformName.isNotEmpty 
            ? result.device.platformName 
            : 'Unknown';
        return name != 'Unknown';
      }).toList();
    }
  }

  Color _getRssiColor(int rssi) {
    if (rssi >= -50) return Colors.green;
    if (rssi >= -70) return Colors.orange;
    return Colors.red;
  }

  Widget _buildDeviceCard(ScanResult result) {
    final device = result.device;
    final name = device.platformName.isNotEmpty ? device.platformName : 'Unknown';
    final rssi = result.rssi;
    final address = device.remoteId.toString();
    
    // Check if this might be an Even G1 device
    final isEvenCandidate = name.toLowerCase().contains('even') || 
                           name.toLowerCase().contains('g1') ||
                           name.toLowerCase().contains('glass') ||
                           name.toLowerCase().contains('pair') ||
                           name.toLowerCase().contains('realities') ||
                           address.toUpperCase().startsWith('A4:') ||  // Common Even prefix
                           address.toUpperCase().startsWith('B4:') ||  // Common Even prefix
                           (result.advertisementData.serviceUuids.isNotEmpty && 
                            result.advertisementData.serviceUuids.any((uuid) => 
                              uuid.toString().toLowerCase().contains('6e40') ||  // UART service family
                              uuid.toString().toLowerCase().contains('180f')     // Battery service
                            ));

    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: isEvenCandidate ? Colors.green.shade50 : null,
      child: ListTile(
        leading: Icon(
          Icons.bluetooth,
          color: _getRssiColor(rssi),
        ),
        title: Text(
          name,
          style: TextStyle(
            fontWeight: isEvenCandidate ? FontWeight.bold : FontWeight.normal,
            color: isEvenCandidate ? Colors.green.shade800 : null,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Address: $address'),
            Text('RSSI: ${rssi}dBm'),
            if (result.advertisementData.serviceUuids.isNotEmpty)
              Text('Services: ${result.advertisementData.serviceUuids.map((uuid) => uuid.toString().length > 8 ? uuid.toString().substring(0, 8) : uuid.toString()).join(', ')}'),
            if (isEvenCandidate)
              Text(
                'Potential Even G1 Device!',
                style: TextStyle(
                  color: Colors.green.shade800,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ],
        ),
        trailing: Text(
          'Now',
          style: TextStyle(fontSize: 12),
        ),
        onTap: () {
          _showDeviceDetails(result);
        },
      ),
    );
  }

  void _showDeviceDetails(ScanResult result) {
    final device = result.device;
    final ad = result.advertisementData;
    final deviceName = device.platformName.isNotEmpty ? device.platformName : 'Unknown Device';
    
    // Check if this looks like an Even G1 device
    final isEvenG1 = _isEvenG1Device(deviceName);
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(deviceName),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Address: ${device.remoteId}'),
              Text('RSSI: ${result.rssi}dBm'),
              Text('Connectable: ${ad.connectable}'),
              Text('TX Power: ${ad.txPowerLevel ?? 'N/A'}'),
              if (ad.localName.isNotEmpty) Text('Local Name: ${ad.localName}'),
              if (isEvenG1) ...[
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'This appears to be an Even G1 device!',
                    style: TextStyle(
                      color: Colors.green.shade800,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
              if (ad.serviceUuids.isNotEmpty) ...[
                SizedBox(height: 8),
                Text('Service UUIDs:', style: TextStyle(fontWeight: FontWeight.bold)),
                ...ad.serviceUuids.map((uuid) => Text('  • $uuid')),
              ],
              if (ad.serviceData.isNotEmpty) ...[
                SizedBox(height: 8),
                Text('Service Data:', style: TextStyle(fontWeight: FontWeight.bold)),
                ...ad.serviceData.entries.map((entry) => 
                  Text('  • ${entry.key}: ${entry.value.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}')),
              ],
              if (ad.manufacturerData.isNotEmpty) ...[
                SizedBox(height: 8),
                Text('Manufacturer Data:', style: TextStyle(fontWeight: FontWeight.bold)),
                ...ad.manufacturerData.entries.map((entry) => 
                  Text('  • ${entry.key}: ${entry.value.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}')),
              ],
            ],
          ),
        ),
        actions: [
          if (isEvenG1)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Use G1 Scanner for connection', style: TextStyle(color: Colors.blue)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close'),
          ),
        ],
      ),
    );
  }

  bool _isEvenG1Device(String deviceName) {
    return deviceName.contains('_L_') || deviceName.contains('_R_') || 
           deviceName.toLowerCase().contains('even') ||
           deviceName.toLowerCase().contains('g1');
  }

  void _connectToEvenG1(BluetoothDevice device) async {
    try {
      _showSnackBar('Connecting to ${device.platformName}...');
      
      // Connect to the device
      await device.connect(timeout: Duration(seconds: 15), autoConnect: false);
      
      // Add to connected devices list
      setState(() {
        if (!connectedDevices.contains(device)) {
          connectedDevices.add(device);
        }
        hasEvenG1Connected = true;
      });
      
      _showSnackBar('✅ Connected to ${device.platformName}!');
      
      // Discover services
      List<BluetoothService> services = await device.discoverServices();
      
      _showSnackBar('Discovered ${services.length} services');
      
      // Look for UART service and setup characteristics
      for (BluetoothService service in services) {
        if (service.uuid.toString().toLowerCase().contains('6e400001')) {
          _showSnackBar('🎯 Found Even G1 UART service!');
          
          // Setup characteristics for communication
          for (BluetoothCharacteristic characteristic in service.characteristics) {
            if (characteristic.uuid.toString().toLowerCase().contains('6e400002')) {
              _showSnackBar('📤 Found TX characteristic (write)');
            } else if (characteristic.uuid.toString().toLowerCase().contains('6e400003')) {
              _showSnackBar('📥 Found RX characteristic (read)');
              // Enable notifications
              await characteristic.setNotifyValue(true);
            }
          }
          break;
        }
      }
      
      // Listen for disconnection (with mounted check)
      device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          if (mounted) {
            setState(() {
              connectedDevices.remove(device);
              hasEvenG1Connected = connectedDevices.isNotEmpty;
            });
            _showSnackBar('❌ ${device.platformName} disconnected');
          }
        }
      });
      
    } catch (e) {
      _showSnackBar('❌ Connection failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('BLE Device Scanner'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          // Status section
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(16),
            color: _getStatusColor(),
            child: Column(
              children: [
                Text(
                  'Bluetooth Status: ${_getStatusText()}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (hasEvenG1Connected) ...[
                  SizedBox(height: 8),
                  Container(
                    padding: EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.green.shade700,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '✅ Even G1 Connected (${connectedDevices.length} devices)',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
                if (isScanning) ...[
                  SizedBox(height: 8),
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 4),
                  Text('Scanning...', style: TextStyle(color: Colors.white)),
                ],
              ],
            ),
          ),
          
          // Control buttons
          Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: adapterState == BluetoothAdapterState.on && !isScanning ? _startScan : null,
                        child: Text('Start Scan'),
                      ),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isScanning ? _stopScan : null,
                        child: Text('Stop Scan'),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Checkbox(
                      value: showUnknownDevices,
                      onChanged: (value) {
                        setState(() {
                          showUnknownDevices = value ?? false;
                        });
                      },
                    ),
                    Expanded(
                      child: Text(
                        'Show Unknown devices',
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          
          // Results section
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Found ${_getFilteredResults().length} devices (${scanResults.length} total):',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          
          // Device list
          Expanded(
            child: _getFilteredResults().isEmpty
                ? Center(
                    child: Text(
                      isScanning 
                          ? 'Scanning for devices...' 
                          : scanResults.isEmpty
                              ? 'No devices found. Tap "Start Scan" to begin.'
                              : 'No devices match current filter.',
                      style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                    ),
                  )
                : ListView.builder(
                    itemCount: _getFilteredResults().length,
                    itemBuilder: (context, index) => _buildDeviceCard(_getFilteredResults()[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor() {
    switch (adapterState) {
      case BluetoothAdapterState.on:
        return Colors.green;
      case BluetoothAdapterState.off:
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _getStatusText() {
    switch (adapterState) {
      case BluetoothAdapterState.on:
        return 'Enabled';
      case BluetoothAdapterState.off:
        return 'Disabled';
      case BluetoothAdapterState.turningOn:
        return 'Turning On';
      case BluetoothAdapterState.turningOff:
        return 'Turning Off';
      default:
        return 'Unknown';
    }
  }
}