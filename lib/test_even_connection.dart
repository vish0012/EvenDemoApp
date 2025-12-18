import 'package:demo_ai_even/ble_manager.dart';
import 'package:demo_ai_even/services/text_service.dart';
import 'package:demo_ai_even/bluetooth_test_tool.dart';
import 'package:demo_ai_even/even_g1_scanner.dart';
import 'package:demo_ai_even/g1_connection_manager.dart';
import 'package:demo_ai_even/debug_log_window.dart';
import 'package:demo_ai_even/views/audio_recorder_page.dart';
import 'package:flutter/material.dart';
import 'dart:async';

/// Even G1接続テスト用の簡単なサンプルコード
class EvenConnectionTest extends StatefulWidget {
  const EvenConnectionTest({super.key});

  @override
  State<EvenConnectionTest> createState() => _EvenConnectionTestState();
}

class _EvenConnectionTestState extends State<EvenConnectionTest> {
  String connectionStatus = 'Not connected';
  String g1ConnectionStatus = 'Not connected';
  StreamSubscription? g1ConnectionSubscription;
  
  // Text input controls
  final TextEditingController _textController = TextEditingController();
  final List<String> _presetMessages = [
    'Hello Even G1!',
    'How are you today?',
    'This is a test from Flutter',
    'Weather is nice today ☀️',
    'Meeting starts in 5 minutes',
    'Don\'t forget to take a break',
    'Good morning! ☀️',
    'Time for lunch! 🍽️',
    'Great job today! 👏',
  ];
  
  String get currentMessage => _textController.text.isNotEmpty 
      ? _textController.text 
      : 'Hello Even G1!\n\nThis is a test message from Flutter.';

  @override
  void initState() {
    super.initState();
    _initBleManager();
    _initG1ConnectionManager();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateConnectionStatus();
  }

  @override
  void dispose() {
    g1ConnectionSubscription?.cancel();
    _textController.dispose();
    super.dispose();
  }

  void _initBleManager() {
    final bleManager = BleManager.get();
    bleManager.onStatusChanged = () {
      setState(() {
        connectionStatus = bleManager.getConnectionStatus();
      });
    };
    bleManager.setMethodCallHandler();
    bleManager.startListening();
  }

  void _initG1ConnectionManager() {
    // Listen to G1 connection changes
    g1ConnectionSubscription = G1ConnectionManager.instance.pairsStream.listen((_) {
      if (mounted) {
        setState(() {
          g1ConnectionStatus = G1ConnectionManager.instance.connectionStatus;
        });
      }
    });
    
    // Initialize with current status
    g1ConnectionStatus = G1ConnectionManager.instance.connectionStatus;
    
    DebugLogger.instance.addLog('🏠 Main screen initialized with G1 connection monitoring');
  }

  void _updateConnectionStatus() {
    setState(() {
      connectionStatus = BleManager.get().getConnectionStatus();
      g1ConnectionStatus = G1ConnectionManager.instance.connectionStatus;
    });
  }

  Future<void> _startScan() async {
    await BleManager.get().startScan();
  }

  Future<void> _sendTestMessage() async {
    if (G1ConnectionManager.instance.hasConnectedDevice) {
      DebugLogger.instance.addLog('📤 Sending test message via new G1 system...');
      
      // Show loading state
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔄 Sending message to G1...'),
          duration: Duration(seconds: 2),
        ),
      );
      
      try {
        final success = await G1ConnectionManager.instance.sendTextToConnectedDevices(currentMessage);
        
        if (success) {
          DebugLogger.instance.addLog('✅ Test message sent successfully via G1 system');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Test message sent to Even G1!'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          DebugLogger.instance.addLog('❌ Test message sending failed via G1 system');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ Failed to send message to G1'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } catch (e) {
        DebugLogger.instance.addLog('❌ Test message sending error: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error sending message: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } else if (BleManager.get().isConnected) {
      DebugLogger.instance.addLog('📤 Sending test message via legacy system...');
      await TextService.get.startSendText(currentMessage);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Test message sent to Even G1!')),
      );
    } else {
      DebugLogger.instance.addLog('❌ No G1 connection available for sending message');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please connect to Even G1 first')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Even G1 Connection Test'),
        backgroundColor: Colors.blue[700],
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // G1 Connection Status
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'G1 Connection Status:',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      g1ConnectionStatus,
                      style: TextStyle(
                        fontSize: 16,
                        color: G1ConnectionManager.instance.hasConnectedDevice 
                            ? Colors.green 
                            : Colors.red,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Legacy System Status:',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      connectionStatus,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 20),
            
            
            // G1 Scanner Button
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => EvenG1Scanner()),
                );
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(16),
                backgroundColor: Colors.green[600],
              ),
              child: const Text(
                'G1 Scanner (L/R Pairing)',
                style: TextStyle(fontSize: 16, color: Colors.white),
              ),
            ),
            
            const SizedBox(height: 10),
            
            // BLE Test Tool Button
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => BluetoothTestTool()),
                );
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(16),
                backgroundColor: Colors.purple[600],
              ),
              child: const Text(
                'General BLE Scanner',
                style: TextStyle(fontSize: 16, color: Colors.white),
              ),
            ),
            
            const SizedBox(height: 20),
            
            // Audio Recorder Page Button
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AudioRecorderPage()),
                );
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(16),
                backgroundColor: Colors.orange[700],
              ),
              child: const Text(
                'Audio Transcription Tool',
                style: TextStyle(fontSize: 16, color: Colors.white),
              ),
            ),
            const SizedBox(height: 20),
            
            // Text Input Section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.edit, size: 20, color: Colors.blue[700]),
                        SizedBox(width: 8),
                        const Text(
                          'Message to Send:',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    
                    // Text input field
                    TextField(
                      controller: _textController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Enter your message here...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        contentPadding: EdgeInsets.all(12),
                      ),
                      onChanged: (value) {
                        setState(() {}); // Refresh to show character count
                      },
                    ),
                    
                    const SizedBox(height: 8),
                    
                    // Character count and clear button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_textController.text.length} characters',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                        if (_textController.text.isNotEmpty)
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _textController.clear();
                              });
                            },
                            child: Text('Clear'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Quick Messages (Compact)
            ExpansionTile(
              title: Row(
                children: [
                  Icon(Icons.message, size: 18, color: Colors.green[700]),
                  SizedBox(width: 8),
                  const Text(
                    'Quick Messages',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: _presetMessages.map((message) {
                      return ActionChip(
                        label: Text(
                          message,
                          style: TextStyle(fontSize: 11),
                        ),
                        onPressed: () {
                          setState(() {
                            _textController.text = message;
                          });
                        },
                        backgroundColor: Colors.blue[50],
                        side: BorderSide(color: Colors.blue[200]!),
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 20),
            
            // Send Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (G1ConnectionManager.instance.hasConnectedDevice || BleManager.get().isConnected)
                    ? _sendTestMessage 
                    : null,
                icon: Icon(Icons.send, color: Colors.white),
                label: Text(
                  _textController.text.isNotEmpty 
                      ? 'Send Message to Even G1' 
                      : 'Send Default Message to Even G1',
                  style: TextStyle(fontSize: 16, color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.all(16),
                  backgroundColor: (G1ConnectionManager.instance.hasConnectedDevice || BleManager.get().isConnected)
                      ? Colors.green[600] 
                      : Colors.grey,
                ),
              ),
            ),
            
            const SizedBox(height: 8),
            
            // Message preview (compact)
            if (_textController.text.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  border: Border.all(color: Colors.blue[200]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Preview: ${currentMessage.length > 50 ? currentMessage.substring(0, 50) + "..." : currentMessage}',
                  style: TextStyle(fontSize: 12, color: Colors.blue[800]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}