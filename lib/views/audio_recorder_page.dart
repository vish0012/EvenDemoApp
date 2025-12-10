import 'dart:async';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_sound/flutter_sound.dart';
import '../services/openai_service.dart';
import 'widgets/sound_visualizer.dart';

class AudioRecorderPage extends StatefulWidget {
  const AudioRecorderPage({super.key});

  @override
  State<AudioRecorderPage> createState() => _AudioRecorderPageState();
}

class _AudioRecorderPageState extends State<AudioRecorderPage> {
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();
  // Securely access the API key from the environment
  final OpenaiService _openaiService = OpenaiService(apiKey: dotenv.env['OPENAI_API_KEY'] ?? '');

  bool _isRecording = false;
  bool _isTranscribing = false;
  bool _isRecorderInitialized = false;
  String? _audioPath;
  String _transcription = "Transcription will appear here...";
  String _status = "Press 'Record' to start.";

  List<Input> _audioDevices = [];
  Input? _selectedDevice;

  StreamSubscription? _recorderSubscription;
  List<double> _ampHistory = [];

  @override
  void initState() {
    super.initState();
    _initRecorder();
  }

  Future<void> _initRecorder() async {
    await _recorder.openRecorder();
    _isRecorderInitialized = true;
    _checkPermissionsAndLoadDevices();
  }

  Future<void> _checkPermissionsAndLoadDevices() async {
    final micStatus = await Permission.microphone.request();
    if (micStatus.isGranted) {
      _loadDevices();
    } else {
      setState(() {
        _status = "Microphone permission is required to use this feature.";
      });
    }
  }

  Future<void> _loadDevices() async {
    if (!_isRecorderInitialized) return;
    var devices = await _recorder.getAvailableInputs();
    if (devices == null) return;
    setState(() {
      _audioDevices = devices;
      // Try to auto-select a USB device if available, otherwise use the first one.
      _selectedDevice = _audioDevices.firstWhere(
        (d) => d.label.toLowerCase().contains('usb'),
        orElse: () => _audioDevices.isNotEmpty ? _audioDevices.first : null,
      );
      _status = _selectedDevice != null
          ? "Ready. Using: ${_selectedDevice!.label}"
          : "No audio input device found.";
    });
  }

  Future<void> _startRecording() async {
    if (_selectedDevice == null) {
      setState(() => _status = "No audio device selected!");
      return;
    }

    try {
      if (_selectedDevice != null) {
        // We need to subscribe to get decibel levels
        await _recorder.setSubscriptionDuration(const Duration(milliseconds: 100));

        _recorderSubscription = _recorder.onProgress!.listen((e) {
          if (e.decibels != null) {
            setState(() {
              // Normalize decibel value to a 0-1 range for visualization
              final double normalized = (e.decibels! + 120) / 120;
              _ampHistory.add(normalized.clamp(0.0, 1.0));
              // Keep the list at a manageable size
              if (_ampHistory.length > 100) {
                _ampHistory.removeAt(0);
              }
            });
          }
        });
        await _recorder.setInput(_selectedDevice!.id);
      }

      final directory = await getApplicationDocumentsDirectory();
      final path = '${directory.path}/recording.aac';

      await _recorder.startRecorder(
        toFile: path,
        codec: Codec.aacMP4,
      );
      setState(() {
        _isRecording = true;
        _status = "Recording...";
      });
    } catch (e) {
      setState(() => _status = "Error starting recording: $e");
    }
  }

  Future<void> _stopRecording() async {
    try {
      await _recorderSubscription?.cancel();
      _recorderSubscription = null;
      final path = await _recorder.stopRecorder();
      setState(() {
        _isRecording = false;
        _audioPath = path;
        _status = "Recording stopped. Ready to transcribe.";
        _ampHistory.clear();
      });
    } catch (e) {
      setState(() => _status = "Error stopping recording: $e");
    }
  }

  Future<void> _transcribe() async {
    if (_audioPath == null) {
      setState(() => _status = "No recording available to transcribe.");
      return;
    }

    setState(() {
      _status = "Transcribing, please wait...";
      _isTranscribing = true;
      _transcription = "";
    });

    try {
      final result = await _openaiService.transcribeAudio(_audioPath!);
      setState(() {
        _transcription = result;
        _status = "Transcription complete!";
        _isTranscribing = false;
      });
    } catch (e) {
      setState(() {
        _transcription = "Error: $e";
        _status = "Transcription failed.";
        _isTranscribing = false;
      });
    }
  }

  @override
  void dispose() {
    _recorder.closeRecorder();
    _recorderSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("USB Audio to Text")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDeviceSelector(),
            const SizedBox(height: 20),
            Text(_status, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 20),
            if (_isRecording)
              SizedBox(
                height: 80,
                child: SoundVisualizer(amplitudes: _ampHistory),
              )
            else
              const SizedBox(height: 80),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: Icon(_isRecording ? Icons.stop : Icons.mic),
              label: Text(_isRecording ? "Stop Recording" : "Start Recording"),
              onPressed: _isRecording ? _stopRecording : _startRecording,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isRecording ? Colors.red : Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 10),
            if (_isTranscribing)
              const Center(child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(),
              ))
            else
              ElevatedButton.icon(
                icon: const Icon(Icons.translate),
                label: const Text("Transcribe Audio"),
                onPressed: (_audioPath != null && !_isRecording) ? _transcribe : null,
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
              ),
            const SizedBox(height: 20),
            const Text("Transcription:", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(child: Text(_transcription)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceSelector() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text("Input: "),
        DropdownButton<Input>(
          value: _selectedDevice,
          hint: const Text("Select Device"),
          items: _audioDevices.map((device) {
            return DropdownMenuItem(value: device, child: Text(device.label));
          }).toList(),
          onChanged: (device) {
            setState(() {
              _selectedDevice = device;
              _status = "Ready. Using: ${_selectedDevice?.label ?? '...'}";
            });
          },
        ),
        IconButton(icon: const Icon(Icons.refresh), onPressed: _loadDevices),
      ],
    );
  }
}