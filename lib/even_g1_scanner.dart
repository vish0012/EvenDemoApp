import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'g1_connection_manager.dart';
import 'debug_log_window.dart';

class EvenG1Scanner extends StatefulWidget {
  @override
  _EvenG1ScannerState createState() => _EvenG1ScannerState();
}


class _EvenG1ScannerState extends State<EvenG1Scanner> {
  bool isScanning = false;
  BluetoothAdapterState adapterState = BluetoothAdapterState.unknown;
  StreamSubscription<List<ScanResult>>? scanSubscription;
  StreamSubscription<BluetoothAdapterState>? adapterSubscription;
  StreamSubscription<Map<String, G1DevicePair>>? pairsSubscription;
  
  Map<String, G1DevicePair> g1Pairs = {};

  @override
  void initState() {
    super.initState();
    _initBluetooth();
    
    // Listen to G1 connection manager updates
    pairsSubscription = G1ConnectionManager.instance.pairsStream.listen((pairs) {
      if (mounted) {
        setState(() {
          g1Pairs = pairs;
        });
      }
    });
    
    // Initialize with current pairs
    g1Pairs = G1ConnectionManager.instance.pairs;
    
    DebugLogger.instance.addLog('📱 G1 Scanner initialized');
  }

  @override
  void dispose() {
    DebugLogger.instance.addLog('🔄 G1 Scanner disposing...');
    scanSubscription?.cancel();
    adapterSubscription?.cancel();
    pairsSubscription?.cancel();
    
    // Don't disconnect here - let the connection manager handle it globally
    DebugLogger.instance.addLog('✅ G1 Scanner disposed without disconnecting devices');
    
    super.dispose();
  }

  void _initBluetooth() async {
    adapterSubscription = FlutterBluePlus.adapterState.listen((state) {
      if (mounted) {
        setState(() {
          adapterState = state;
        });
      }
    });

    adapterState = await FlutterBluePlus.adapterState.first;
    if (mounted) {
      setState(() {});
    }
  }

  Future<bool> _requestBluetoothPermissions() async {
    if (!Platform.isAndroid) {
      return true; // iOS/macOS handled automatically
    }

    DebugLogger.instance.addLog('📋 Requesting Bluetooth permissions...');

    // Android 12+ (API 31+)
    if (await Permission.bluetoothScan.request().isGranted &&
        await Permission.bluetoothConnect.request().isGranted) {
      DebugLogger.instance.addLog('✅ Bluetooth permissions granted');
      return true;
    }

    DebugLogger.instance.addLog('❌ Bluetooth permissions denied');

    // Show settings dialog if permanently denied
    if (await Permission.bluetoothScan.isPermanentlyDenied ||
        await Permission.bluetoothConnect.isPermanentlyDenied) {
      DebugLogger.instance.addLog('⚙️ Opening app settings...');
      await openAppSettings();
    }

    return false;
  }

  void _startG1Scan() async {
    if (adapterState != BluetoothAdapterState.on) {
      DebugLogger.instance.addLog('❌ Bluetooth is not enabled');
      return;
    }

    // Request Bluetooth permissions
    if (!await _requestBluetoothPermissions()) {
      DebugLogger.instance.addLog('❌ Cannot scan without permissions');
      return;
    }

    // Check Bluetooth support
    try {
      if (await FlutterBluePlus.isSupported == false) {
        DebugLogger.instance.addLog('❌ Bluetooth not supported by this device');
        return;
      }
    } catch (e) {
      DebugLogger.instance.addLog('⚠️ Bluetooth check error: $e');
      return;
    }

    DebugLogger.instance.addLog('🔍 Starting G1 scan...');
    setState(() {
      isScanning = true;
    });

    // Clear previous scan results but keep connections
    G1ConnectionManager.instance.clearPairs();

    try {
      await FlutterBluePlus.startScan(
        timeout: Duration(seconds: 15),
        androidUsesFineLocation: false,
      );

      scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        for (var result in results) {
          _processG1Device(result);
        }
      });

      await FlutterBluePlus.isScanning.where((scanning) => !scanning).first;
      
      if (mounted) {
        setState(() {
          isScanning = false;
        });
      }
    } catch (e) {
      print('Error starting G1 scan: $e');
      if (mounted) {
        setState(() {
          isScanning = false;
        });
      }
      DebugLogger.instance.addLog('❌ Error starting scan: $e');
    }
  }

  void _processG1Device(ScanResult result) {
    final device = result.device;
    final name = device.platformName;
    
    // Check if this is a G1 device with L/R pattern
    if (!_isG1Device(name)) return;
    
    // Extract base name, side, and identifier from device name
    // Expected format: "Something_L_Identifier" or "Something_R_Identifier"
    final parts = name.split('_');
    if (parts.length < 3) return;
    
    String? side;
    String? baseName;
    int sideIndex = -1;
    
    // Find L or R in the parts
    for (int i = 0; i < parts.length; i++) {
      if (parts[i] == 'L' || parts[i] == 'R') {
        side = parts[i];
        sideIndex = i;
        break;
      }
    }
    
    if (side == null || sideIndex == -1) return;
    
    // Create base name from parts before the L/R identifier
    // For "Even G1_67_L_EC8F2D", baseName would be "Even G1_67"
    baseName = parts.sublist(0, sideIndex).join('_');
    
    // Add to global connection manager
    G1ConnectionManager.instance.addOrUpdatePair(baseName!, device, side!);
  }

  bool _isG1Device(String deviceName) {
    return deviceName.contains('_L_') || 
           deviceName.contains('_R_') ||
           deviceName.toLowerCase().contains('even') ||
           deviceName.toLowerCase().contains('g1');
  }

  void _connectToG1Pair(G1DevicePair pair) async {
    final success = await G1ConnectionManager.instance.connectToPair(pair.baseName);
    if (success) {
      DebugLogger.instance.addLog('✅ Successfully connected to ${pair.displayName}');
    } else {
      DebugLogger.instance.addLog('❌ Failed to connect to ${pair.displayName}');
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Even G1 Scanner'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(Icons.bug_report),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => DebugLogWindow()),
              );
            },
            tooltip: 'Open Debug Log Window',
          ),
        ],
      ),
      body: Column(
        children: [
          // Status section
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(16),
            color: adapterState == BluetoothAdapterState.on 
                ? Colors.green 
                : Colors.red,
            child: Column(
              children: [
                Text(
                  'Bluetooth Status: ${adapterState == BluetoothAdapterState.on ? "Enabled" : "Disabled"}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (isScanning) ...[
                  SizedBox(height: 8),
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 4),
                  Text('Scanning for G1 devices...', style: TextStyle(color: Colors.white)),
                ],
              ],
            ),
          ),
          
          // Control button
          Padding(
            padding: EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: adapterState == BluetoothAdapterState.on && !isScanning 
                    ? _startG1Scan 
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.all(16),
                ),
                child: Text(
                  'Start G1 Scan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
          
          // Results section
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Found ${g1Pairs.length} G1 pairs:',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          
          // G1 pairs list
          Expanded(
            child: g1Pairs.isEmpty
                ? Center(
                    child: Text(
                      isScanning 
                          ? 'Scanning for G1 devices...' 
                          : 'No G1 pairs found. Tap "Start G1 Scan" to begin.',
                      style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    itemCount: g1Pairs.length,
                    itemBuilder: (context, index) {
                      final pair = g1Pairs.values.elementAt(index);
                      return _buildG1PairCard(pair);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildG1PairCard(G1DevicePair pair) {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  pair.displayName,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: pair.statusColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    pair.status,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            
            SizedBox(height: 8),
            
            // Device details
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Left Device:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        pair.leftDevice?.platformName ?? 'Not found',
                        style: TextStyle(
                          color: pair.leftDevice != null ? Colors.green : Colors.red,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Right Device:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        pair.rightDevice?.platformName ?? 'Not found',
                        style: TextStyle(
                          color: pair.rightDevice != null ? Colors.green : Colors.red,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            
            SizedBox(height: 12),
            
            // Connect button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: pair.isComplete && !pair.isConnecting && !pair.isConnected
                    ? () => _connectToG1Pair(pair)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: pair.isConnected 
                      ? Colors.green 
                      : pair.isComplete 
                          ? Colors.blue 
                          : Colors.grey,
                  foregroundColor: Colors.white,
                ),
                child: Text(
                  pair.isConnected 
                      ? '✅ Connected' 
                      : pair.isConnecting 
                          ? '🔄 Connecting...'
                          : pair.isComplete 
                              ? 'Connect to G1 Pair'
                              : 'Waiting for both devices...',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}