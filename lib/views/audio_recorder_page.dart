import 'dart:async';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import '../services/openai_service.dart';
import 'sound_visualizer.dart'; // Adjusted path

class AudioRecorderPage extends StatefulWidget {
  const AudioRecorderPage({super.key});

  @override
  State<AudioRecorderPage> createState() => _AudioRecorderPageState();
}

class _AudioRecorderPageState extends State<AudioRecorderPage> {
  final AudioRecorder _recorder = AudioRecorder();

  late final OpenaiService _openaiService = OpenaiService(
    apiKey: dotenv.env['OPENAI_API_KEY'] ?? '',
  );

  bool _isRecording = false;
  bool _isTranscribing = false;
  bool _isRecorderInitialized = false;

  String? _audioPath;
  String _transcription = "Transcription will appear here...";
  String _status = "Press 'Record' to start.";

  final List<double> _ampHistory = [];
  Timer? _amplitudeTimer;
  bool _isSamplingAmplitude = false;

  List<InputDevice> _availableInputs = [];
  InputDevice? _selectedInput;
  InputDevice? _activeInput;

  @override
  void initState() {
    super.initState();
    _initRecorder();
  }

  Future<void> _initRecorder() async {
    if (_openaiService.apiKey.isEmpty) {
      setState(() => _status = "OPENAI_API_KEY is missing in .env");
      return;
    }

    final micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) {
      if (!mounted) return;
      setState(() => _status = "Microphone permission is required.");
      return;
    }

    final hasRecorderPermission = await _recorder.hasPermission();
    if (!hasRecorderPermission) {
      if (!mounted) return;
      setState(() => _status = "Recorder permission denied by the OS.");
      return;
    }

    await _loadInputDevices();

    if (!mounted) return;
    setState(() {
      _isRecorderInitialized = true;
      _status = "Ready. Recording input: ${_deviceLabel(_selectedInput)}";
    });
  }

  Future<void> _startRecording() async {
    if (!_isRecorderInitialized) {
      setState(() => _status = "Recorder not ready yet.");
      return;
    }

    try {
      final directory = await getApplicationDocumentsDirectory();
      final path =
          '${directory.path}/recording_${DateTime.now().millisecondsSinceEpoch}.m4a';

      final config = RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: 44100,
        numChannels: 1,
        device: _selectedInput,
        noiseSuppress: true,
        echoCancel: true,
      );

      await _recorder.start(config, path: path);
      _startAmplitudePolling();

      if (!mounted) return;
      setState(() {
        _isRecording = true;
        _audioPath = path;
        _activeInput = _selectedInput;
        _status = "Recording via ${_deviceLabel(_activeInput)}";
      });
    } catch (e) {
      _stopAmplitudePolling();
      if (!mounted) return;
      setState(() => _status = "Error starting recording: $e");
    }
  }

  Future<void> _stopRecording() async {
    try {
      final stoppedPath = await _recorder.stop();
      _stopAmplitudePolling();

      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _audioPath = stoppedPath ?? _audioPath;
        _status = "Recording stopped. Ready to transcribe.";
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = "Error stopping recording: $e");
    }
  }

  Future<void> _transcribe() async {
    final path = _audioPath;
    if (path == null) {
      setState(() => _status = "No recording available to transcribe.");
      return;
    }

    setState(() {
      _status = "Transcribing, please wait...";
      _isTranscribing = true;
      _transcription = "";
    });

    try {
      final result = await _openaiService.transcribeAudio(
        filePath: path,
        model: "whisper-1",
      );

      if (!mounted) return;
      setState(() {
        _transcription = result;
        _status = "Transcription complete!";
        _isTranscribing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _transcription = "Error: $e";
        _status = "Transcription failed.";
        _isTranscribing = false;
      });
    }
  }

  @override
  void dispose() {
    _stopAmplitudePolling();
    unawaited(_recorder.stop());
    unawaited(_recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: const Text("Audio to Text")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _status,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            _buildDeviceInfo(),
            const SizedBox(height: 20),
            SizedBox(
              height: 80,
              child: _isRecording
                  ? SoundVisualizer(amplitudes: _ampHistory)
                  : const SizedBox.shrink(),
            ),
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
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16.0),
                  child: CircularProgressIndicator(),
                ),
              )
            else
              ElevatedButton.icon(
                icon: const Icon(Icons.translate),
                label: const Text("Transcribe Audio"),
                onPressed: (_audioPath != null && !_isRecording) ? _transcribe : null,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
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

  Widget _buildDeviceInfo() {
    final hasMultipleOptions = _availableInputs.length > 1;
    final currentLabel = _deviceLabel(_activeInput ?? _selectedInput);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasMultipleOptions)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text("Input device: "),
              DropdownButton<InputDevice?>(
                value: _selectedInput,
                onChanged: _isRecording
                    ? null
                    : (device) {
                        setState(() {
                          _selectedInput = device;
                          _status =
                              "Ready. Recording input: ${_deviceLabel(device)}";
                        });
                      },
                items: [
                  const DropdownMenuItem<InputDevice?>(
                    value: null,
                    child: Text("System default"),
                  ),
                  ..._availableInputs.map(
                    (device) => DropdownMenuItem<InputDevice?>(
                      value: device,
                      child: Text(
                        device.label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        Text(
          "Recording input: $currentLabel",
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _loadInputDevices() async {
    try {
      final devices = await _recorder.listInputDevices();
      if (!mounted) return;
      setState(() {
        _availableInputs = devices;
        if (_selectedInput == null && devices.length == 1) {
          _selectedInput = devices.first;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _availableInputs = [];
        _selectedInput = null;
      });
    }
  }

  void _startAmplitudePolling() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _sampleAmplitude(),
    );
  }

  void _stopAmplitudePolling() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
    _isSamplingAmplitude = false;
    _ampHistory.clear();
  }

  Future<void> _sampleAmplitude() async {
    if (_isSamplingAmplitude || !_isRecording) return;
    _isSamplingAmplitude = true;
    try {
      final amplitude = await _recorder.getAmplitude();
      final normalized = ((amplitude.current + 120) / 120).clamp(0.0, 1.0);
      if (!mounted) return;
      setState(() {
        _ampHistory.add(normalized);
        if (_ampHistory.length > 100) {
          _ampHistory.removeAt(0);
        }
      });
    } catch (_) {
      // Ignore amplitude errors to keep recording responsive.
    } finally {
      _isSamplingAmplitude = false;
    }
  }

  String _deviceLabel(InputDevice? device) {
    return device?.label ?? "system default";
  }
}
