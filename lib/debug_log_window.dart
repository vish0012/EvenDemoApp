import 'dart:async';
import 'package:flutter/material.dart';

class DebugLogWindow extends StatefulWidget {
  @override
  _DebugLogWindowState createState() => _DebugLogWindowState();
}

class _DebugLogWindowState extends State<DebugLogWindow> {
  final ScrollController _scrollController = ScrollController();
  StreamSubscription? _logSubscription;

  @override
  void initState() {
    super.initState();
    _logSubscription = DebugLogger.instance.logStream.listen((_) {
      if (mounted) {
        setState(() {});
        // Auto-scroll to bottom for new messages
        if (_scrollController.hasClients) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: Duration(milliseconds: 100),
              curve: Curves.easeOut,
            );
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _logSubscription?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Debug Log Window'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(Icons.clear_all),
            onPressed: () {
              DebugLogger.instance.clearLogs();
            },
            tooltip: 'Clear All Logs',
          ),
          IconButton(
            icon: Icon(Icons.save),
            onPressed: () {
              _exportLogs();
            },
            tooltip: 'Export Logs',
          ),
        ],
      ),
      body: Container(
        color: Colors.grey[100],
        child: Column(
          children: [
            // Status bar
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(12),
              color: Colors.indigo[50],
              child: Row(
                children: [
                  Icon(Icons.bug_report, size: 20, color: Colors.indigo),
                  SizedBox(width: 8),
                  Text(
                    'Real-time Debug Log (${DebugLogger.instance.logs.length} messages)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.indigo[800],
                    ),
                  ),
                  Spacer(),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            
            // Log content
            Expanded(
              child: DebugLogger.instance.logs.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.message,
                            size: 48,
                            color: Colors.grey[400],
                          ),
                          SizedBox(height: 16),
                          Text(
                            'Debug logs will appear here...',
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Padding(
                      padding: EdgeInsets.all(8),
                      child: ListView.builder(
                        controller: _scrollController,
                        itemCount: DebugLogger.instance.logs.length,
                        itemBuilder: (context, index) {
                          final logEntry = DebugLogger.instance.logs[index];
                          return _buildLogEntry(logEntry);
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogEntry(LogEntry entry) {
    Color backgroundColor = Colors.transparent;
    Color borderColor = Colors.grey[300]!;
    IconData icon = Icons.info;

    if (entry.message.contains('❌')) {
      backgroundColor = Colors.red[50]!;
      borderColor = Colors.red[200]!;
      icon = Icons.error;
    } else if (entry.message.contains('✅')) {
      backgroundColor = Colors.green[50]!;
      borderColor = Colors.green[200]!;
      icon = Icons.check_circle;
    } else if (entry.message.contains('🎯')) {
      backgroundColor = Colors.blue[50]!;
      borderColor = Colors.blue[200]!;
      icon = Icons.gps_fixed;
    } else if (entry.message.contains('💓')) {
      backgroundColor = Colors.purple[50]!;
      borderColor = Colors.purple[200]!;
      icon = Icons.favorite;
    } else if (entry.message.contains('⚠️')) {
      backgroundColor = Colors.orange[50]!;
      borderColor = Colors.orange[200]!;
      icon = Icons.warning;
    } else if (entry.message.contains('🔄')) {
      backgroundColor = Colors.cyan[50]!;
      borderColor = Colors.cyan[200]!;
      icon = Icons.refresh;
    }

    return Container(
      margin: EdgeInsets.symmetric(vertical: 2),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(color: borderColor, width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 16,
            color: borderColor.withOpacity(0.8),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.message,
                  style: TextStyle(
                    fontSize: 13,
                    fontFamily: 'monospace',
                    color: Colors.black87,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  entry.timestamp,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _exportLogs() {
    final logs = DebugLogger.instance.logs
        .map((entry) => '${entry.timestamp} - ${entry.message}')
        .join('\n');
    
    // For now, just show in a dialog. In a real app, you'd save to file
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Export Logs'),
        content: Container(
          width: double.maxFinite,
          height: 300,
          child: SingleChildScrollView(
            child: Text(
              logs,
              style: TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close'),
          ),
        ],
      ),
    );
  }
}

class LogEntry {
  final String message;
  final String timestamp;

  LogEntry(this.message, this.timestamp);
}

class DebugLogger {
  static final DebugLogger _instance = DebugLogger._internal();
  static DebugLogger get instance => _instance;

  DebugLogger._internal();

  final List<LogEntry> logs = [];
  final StreamController<void> _logController = StreamController<void>.broadcast();
  
  Stream<void> get logStream => _logController.stream;

  void addLog(String message) {
    final timestamp = DateTime.now().toString().substring(0, 19);
    logs.add(LogEntry(message, timestamp));
    
    // Keep only last 500 messages to prevent memory issues
    if (logs.length > 500) {
      logs.removeRange(0, logs.length - 500);
    }
    
    _logController.add(null);
    
    // Also print to console for development
    print('[$timestamp] $message');
  }

  void clearLogs() {
    logs.clear();
    _logController.add(null);
  }

  void dispose() {
    _logController.close();
  }
}