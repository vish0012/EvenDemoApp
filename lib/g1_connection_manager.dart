import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'debug_log_window.dart';
import 'services/evenai_proto.dart';
import 'utils/utils.dart';
import 'services/evenai.dart';

class G1DevicePair {
  String baseName;
  BluetoothDevice? leftDevice;
  BluetoothDevice? rightDevice;
  bool isConnecting = false;
  bool isConnected = false;
  Timer? heartbeatTimer;
  BluetoothCharacteristic? leftTxCharacteristic;
  BluetoothCharacteristic? rightTxCharacteristic;
  BluetoothCharacteristic? leftRxCharacteristic;
  BluetoothCharacteristic? rightRxCharacteristic;

  G1DevicePair(this.baseName);

  bool get isComplete => leftDevice != null && rightDevice != null;
  
  String get displayName => '$baseName Pair';
  
  String get status {
    if (isConnected) return 'Connected';
    if (isConnecting) return 'Connecting...';
    if (isComplete) return 'Ready to Connect';
    if (leftDevice != null) return 'Left Only';
    if (rightDevice != null) return 'Right Only';
    return 'Searching...';
  }
  
  Color get statusColor {
    if (isConnected) return Colors.green;
    if (isConnecting) return Colors.orange;
    if (isComplete) return Colors.blue;
    return Colors.grey;
  }
}

class G1ConnectionManager {
  static final G1ConnectionManager _instance = G1ConnectionManager._internal();
  static G1ConnectionManager get instance => _instance;

  G1ConnectionManager._internal();

  final Map<String, G1DevicePair> _g1Pairs = {};
  final StreamController<Map<String, G1DevicePair>> _pairsController = 
      StreamController<Map<String, G1DevicePair>>.broadcast();
  
  Stream<Map<String, G1DevicePair>> get pairsStream => _pairsController.stream;
  Map<String, G1DevicePair> get pairs => Map.unmodifiable(_g1Pairs);

  // Text sending state
  int _evenaiSeq = 0;
  static const Map<String, dynamic> _reqListen = {};
  static const Map<String, Timer> _reqTimeout = {};

  bool get hasConnectedDevice => _g1Pairs.values.any((pair) => pair.isConnected);
  
  String get connectionStatus {
    final connectedPairs = _g1Pairs.values.where((pair) => pair.isConnected).toList();
    if (connectedPairs.isEmpty) {
      return 'Not connected';
    } else if (connectedPairs.length == 1) {
      return 'Connected: ${connectedPairs.first.displayName}';
    } else {
      return 'Connected: ${connectedPairs.length} pairs';
    }
  }

  void addOrUpdatePair(String baseName, BluetoothDevice device, String side) {
    final pair = _g1Pairs.putIfAbsent(baseName, () => G1DevicePair(baseName));
    
    if (side == 'L') {
      pair.leftDevice = device;
    } else if (side == 'R') {
      pair.rightDevice = device;
    }
    
    DebugLogger.instance.addLog('📱 Updated $baseName: $side device added');
    _notifyPairsChanged();
  }

  Future<bool> connectToPair(String baseName) async {
    final pair = _g1Pairs[baseName];
    if (pair == null || !pair.isComplete) {
      DebugLogger.instance.addLog('❌ Cannot connect to $baseName: pair not complete');
      return false;
    }

    if (pair.isConnected) {
      DebugLogger.instance.addLog('⚠️ $baseName is already connected');
      return true;
    }

    pair.isConnecting = true;
    _notifyPairsChanged();

    try {
      DebugLogger.instance.addLog('🔄 Connecting to ${pair.displayName}...');

      // Wait a bit after scan to let Bluetooth settle (important for Android)
      DebugLogger.instance.addLog('⏳ Waiting for Bluetooth to settle...');
      await Future.delayed(Duration(seconds: 2));

      // Connect to both devices sequentially for better error handling
      DebugLogger.instance.addLog('📱 Connecting to Left device...');
      try {
        DebugLogger.instance.addLog('🔌 Attempting connection to Left device...');
        await pair.leftDevice!.connect(
          timeout: Duration(seconds: 35),
          autoConnect: false,
        );
        DebugLogger.instance.addLog('✅ Left device connected');
      } catch (e) {
        DebugLogger.instance.addLog('❌ Left device connection error: $e');
        throw Exception('Failed to connect Left device: $e');
      }

      DebugLogger.instance.addLog('📱 Connecting to Right device...');
      try {
        DebugLogger.instance.addLog('🔌 Attempting connection to Right device...');
        await pair.rightDevice!.connect(
          timeout: Duration(seconds: 35),
          autoConnect: false,
        );
        DebugLogger.instance.addLog('✅ Right device connected');
      } catch (e) {
        DebugLogger.instance.addLog('❌ Right device connection error: $e');
        // Disconnect left device if right fails
        try {
          await pair.leftDevice!.disconnect();
        } catch (_) {}
        throw Exception('Failed to connect Right device: $e');
      }

      DebugLogger.instance.addLog('✅ Bluetooth connection established for both L and R');

      // Discover services for both devices
      DebugLogger.instance.addLog('🔍 Discovering services...');
      final serviceResults = await Future.wait([
        pair.leftDevice!.discoverServices(),
        pair.rightDevice!.discoverServices(),
      ]);

      DebugLogger.instance.addLog('🔍 Services discovered: L=${serviceResults[0].length}, R=${serviceResults[1].length}');

      // Setup UART characteristics for both devices
      DebugLogger.instance.addLog('⚙️ Setting up UART characteristics...');
      await _setupUARTCharacteristics(pair.leftDevice!, 'Left', pair);
      await _setupUARTCharacteristics(pair.rightDevice!, 'Right', pair);

      // Setup disconnect listeners
      DebugLogger.instance.addLog('👂 Setting up disconnect listeners...');
      _setupDisconnectListeners(pair);

      pair.isConnecting = false;
      pair.isConnected = true;
      _notifyPairsChanged();

      // Start heartbeat to maintain connection
      DebugLogger.instance.addLog('💗 Starting heartbeat mechanism...');
      _startHeartbeat(pair);
      
      DebugLogger.instance.addLog('🎯 ${pair.displayName} is fully ready for communication!');
      return true;

    } catch (e) {
      DebugLogger.instance.addLog('❌ Connection failed for ${pair.displayName}: $e');
      pair.isConnecting = false;
      _notifyPairsChanged();
      return false;
    }
  }

  Future<void> disconnectPair(String baseName, {bool fromDispose = false}) async {
    final pair = _g1Pairs[baseName];
    if (pair == null) return;

    if (fromDispose) {
      DebugLogger.instance.addLog('🔄 Disconnecting ${pair.displayName} from dispose...');
    } else {
      DebugLogger.instance.addLog('🔄 Manually disconnecting ${pair.displayName}...');
    }

    try {
      pair.heartbeatTimer?.cancel();
      pair.heartbeatTimer = null;
      
      if (pair.leftDevice?.isConnected == true) {
        await pair.leftDevice!.disconnect();
      }
      if (pair.rightDevice?.isConnected == true) {
        await pair.rightDevice!.disconnect();
      }
      
      pair.isConnected = false;
      pair.isConnecting = false;
      _notifyPairsChanged();
      
      DebugLogger.instance.addLog('✅ ${pair.displayName} disconnected successfully');
    } catch (e) {
      DebugLogger.instance.addLog('❌ Error disconnecting ${pair.displayName}: $e');
    }
  }

  void disconnectAllPairs({bool fromDispose = false}) {
    DebugLogger.instance.addLog('🔄 Disconnecting all G1 pairs...');
    for (final baseName in _g1Pairs.keys.toList()) {
      disconnectPair(baseName, fromDispose: fromDispose);
    }
  }

  void clearPairs() {
    DebugLogger.instance.addLog('🗑️ Clearing all G1 pairs');
    _g1Pairs.clear();
    _notifyPairsChanged();
  }

  Future<void> _setupUARTCharacteristics(BluetoothDevice device, String side, G1DevicePair pair) async {
    final services = await device.discoverServices();
    
    for (BluetoothService service in services) {
      if (service.uuid.toString().toLowerCase().contains('6e400001')) {
        DebugLogger.instance.addLog('🎯 Found UART service on $side device');
        
        for (BluetoothCharacteristic characteristic in service.characteristics) {
          if (characteristic.uuid.toString().toLowerCase().contains('6e400002')) {
            DebugLogger.instance.addLog('📤 Found TX characteristic on $side');
            // Store TX characteristic for heartbeat
            if (side == 'Left') {
              pair.leftTxCharacteristic = characteristic;
            } else {
              pair.rightTxCharacteristic = characteristic;
            }
          } else if (characteristic.uuid.toString().toLowerCase().contains('6e400003')) {
            DebugLogger.instance.addLog('📥 Found RX characteristic on $side');
            // Store RX characteristic for responses
            if (side == 'Left') {
              pair.leftRxCharacteristic = characteristic;
            } else {
              pair.rightRxCharacteristic = characteristic;
            }
            await characteristic.setNotifyValue(true);
          }
        }
        break;
      }
    }
  }

  void _setupDisconnectListeners(G1DevicePair pair) {
    pair.leftDevice?.connectionState.listen((state) {
      DebugLogger.instance.addLog('⚠️ ${pair.displayName} Left connection state: $state');
      if (state == BluetoothConnectionState.disconnected) {
        pair.isConnected = false;
        pair.heartbeatTimer?.cancel();
        _notifyPairsChanged();
      }
    });

    pair.rightDevice?.connectionState.listen((state) {
      DebugLogger.instance.addLog('⚠️ ${pair.displayName} Right connection state: $state');
      if (state == BluetoothConnectionState.disconnected) {
        pair.isConnected = false;
        pair.heartbeatTimer?.cancel();
        _notifyPairsChanged();
      }
    });
  }

  void _startHeartbeat(G1DevicePair pair) {
    pair.heartbeatTimer?.cancel();
    
    pair.heartbeatTimer = Timer.periodic(Duration(seconds: 8), (timer) async {
      if (!pair.isConnected || 
          pair.leftTxCharacteristic == null || 
          pair.rightTxCharacteristic == null) {
        timer.cancel();
        return;
      }
      
      try {
        // Send simple heartbeat command to both devices
        final heartbeatData = [0x00, 0x00];
        
        await pair.leftTxCharacteristic!.write(heartbeatData, withoutResponse: true);
        await pair.rightTxCharacteristic!.write(heartbeatData, withoutResponse: true);
        
        DebugLogger.instance.addLog('💓 Heartbeat sent to ${pair.displayName}');
      } catch (e) {
        DebugLogger.instance.addLog('❌ Heartbeat failed for ${pair.displayName}: $e');
      }
    });
  }

  // Text sending functionality
  Future<bool> sendTextToConnectedDevices(String text) async {
    final connectedPairs = _g1Pairs.values.where((pair) => pair.isConnected).toList();
    
    if (connectedPairs.isEmpty) {
      DebugLogger.instance.addLog('❌ No connected G1 devices for text sending');
      return false;
    }

    DebugLogger.instance.addLog('📤 Starting text transmission to ${connectedPairs.length} connected pairs');
    
    // Use the first connected pair for text sending
    final pair = connectedPairs.first;
    return await _sendTextToPair(pair, text);
  }

  Future<bool> _sendTextToPair(G1DevicePair pair, String text) async {
    if (!pair.isConnected || 
        pair.leftTxCharacteristic == null || 
        pair.rightTxCharacteristic == null) {
      DebugLogger.instance.addLog('❌ ${pair.displayName} not ready for text sending');
      return false;
    }

    try {
      DebugLogger.instance.addLog('📝 Processing text for ${pair.displayName}: "${text.length > 50 ? text.substring(0, 50) + "..." : text}"');
      
      // Process text using EvenAI method to split into lines
      final textLines = EvenAIDataMethod.measureStringList(text);
      DebugLogger.instance.addLog('📊 Text split into ${textLines.length} lines');

      // Format text for display
      String formattedText;
      if (textLines.length <= 5) {
        // Single screen display
        formattedText = textLines.join('\n');
        if (textLines.length < 4) {
          formattedText = '\n\n$formattedText';
        } else if (textLines.length == 4) {
          formattedText = '\n$formattedText';
        }
      } else {
        // Multi-screen display - show first 5 lines
        formattedText = textLines.take(5).join('\n');
      }

      // Send to G1 devices
      return await _sendFormattedText(pair, formattedText);
      
    } catch (e) {
      DebugLogger.instance.addLog('❌ Text sending failed for ${pair.displayName}: $e');
      return false;
    }
  }

  Future<bool> _sendFormattedText(G1DevicePair pair, String text) async {
    try {
      // Convert text to UTF-8 bytes
      final data = utf8.encode(text);
      final syncSeq = _evenaiSeq & 0xff;

      // Create protocol packets using EvenAI protocol
      final dataList = EvenaiProto.evenaiMultiPackListV2(
        0x4E, // Text command
        data: data,
        syncSeq: syncSeq,
        newScreen: 0x71, // New screen with text display (0x70 + 0x01)
        pos: 0,
        current_page_num: 1,
        max_page_num: 1,
      );
      
      _evenaiSeq++;
      
      DebugLogger.instance.addLog('📦 Created ${dataList.length} packets for transmission');

      // Send to left device first
      DebugLogger.instance.addLog('📡 Sending to Left device...');
      bool leftSuccess = await _sendPacketList(pair.leftTxCharacteristic!, dataList, 'Left');
      
      if (!leftSuccess) {
        DebugLogger.instance.addLog('❌ Left device transmission failed');
        return false;
      }

      // Send to right device
      DebugLogger.instance.addLog('📡 Sending to Right device...');
      bool rightSuccess = await _sendPacketList(pair.rightTxCharacteristic!, dataList, 'Right');
      
      if (!rightSuccess) {
        DebugLogger.instance.addLog('❌ Right device transmission failed');
        return false;
      }

      DebugLogger.instance.addLog('✅ Text successfully sent to both L and R devices');
      return true;

    } catch (e) {
      DebugLogger.instance.addLog('❌ Formatted text sending failed: $e');
      return false;
    }
  }

  Future<bool> _sendPacketList(BluetoothCharacteristic characteristic, List<Uint8List> packets, String side) async {
    try {
      for (int i = 0; i < packets.length; i++) {
        final packet = packets[i];
        DebugLogger.instance.addLog('📤 Sending packet ${i + 1}/${packets.length} to $side (${packet.length} bytes)');
        
        await characteristic.write(packet, withoutResponse: true);
        
        // Small delay between packets
        if (i < packets.length - 1) {
          await Future.delayed(Duration(milliseconds: 50));
        }
      }
      
      DebugLogger.instance.addLog('✅ All packets sent to $side successfully');
      return true;
      
    } catch (e) {
      DebugLogger.instance.addLog('❌ Packet transmission failed for $side: $e');
      return false;
    }
  }

  void _notifyPairsChanged() {
    _pairsController.add(Map.unmodifiable(_g1Pairs));
  }

  void dispose() {
    DebugLogger.instance.addLog('🔄 Disposing G1ConnectionManager...');
    disconnectAllPairs(fromDispose: true);
    _pairsController.close();
  }
}