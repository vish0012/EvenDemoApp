import 'dart:async';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_sound/flutter_sound.dart';
import '../services/openai_service.dart';
import 'sound_visualizer.dart'; // Adjusted path

class AudioRecorderPage extends StatefulWidget {
  const AudioRecorderPage({super.key});

  @override
  State<AudioRecorderPage> createState() => _AudioRecorderPageState();
}

class _AudioRecorderPageState extends State<AudioRecorderPage> {
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();

  late final OpenaiService _openaiService = OpenaiService(
    apiKey: dotenv.env['OPENAI_API_KEY'] ?? '',
  );

  bool _isRecording = false;
  bool _isTranscribing = false;
  bool _isRecorderInitialized = false;

  String? _audioPath;
  String _transcription = "Transcription will appear here...";
  String _status = "Press 'Record' to start.";

  StreamSubscription<RecordingDisposition>? _recorderSubscription;
  final List<double> _ampHistory = [];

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

    await _recorder.openRecorder();
    await _recorder.setSubscriptionDuration(const Duration(milliseconds: 100));

    if (!mounted) return;
    setState(() {
      _isRecorderInitialized = true;
      _status = "Ready. (If you plug a USB mic, the OS usually routes it automatically.)";
    });
  }

  Future<void> _startRecording() async {
    if (!_isRecorderInitialized) {
      setState(() => _status = "Recorder not ready yet.");
      return;
    }

    try {
      await _recorderSubscription?.cancel();
      _recorderSubscription = _recorder.onProgress?.listen((e) {
        final db = e.decibels;
        if (db == null || !mounted) return;

        // Rough normalize [-120..0] -> [0..1]
        final normalized = ((db + 120) / 120).clamp(0.0, 1.0);

        setState(() {
          _ampHistory.add(normalized);
          if (_ampHistory.length > 100) _ampHistory.removeAt(0);
        });
      });

      final directory = await getApplicationDocumentsDirectory();
      final path =
          '${directory.path}/recording_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _recorder.startRecorder(
        toFile: path,
        codec: Codec.aacMP4,
      );

      if (!mounted) return;
      setState(() {
        _isRecording = true;
        _audioPath = path;
        _status = "Recording...";
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = "Error starting recording: $e");
    }
  }

  Future<void> _stopRecording() async {
    try {
      final stoppedPath = await _recorder.stopRecorder();
      await _recorderSubscription?.cancel();
      _recorderSubscription = null;

      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _audioPath = stoppedPath ?? _audioPath;
        _status = "Recording stopped. Ready to transcribe.";
        _ampHistory.clear();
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
    _recorderSubscription?.cancel();
    _recorder.closeRecorder();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
}