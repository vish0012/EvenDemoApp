import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'views/audio_recorder_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load the .env file before the app starts
  await dotenv.load(fileName: ".env"); // put OPENAI_API_KEY here
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Audio to Text',
      theme: ThemeData(useMaterial3: true),
      home: const AudioRecorderPage(),
    );
  }
}
