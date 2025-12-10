import 'package:demo_ai_even/views/audio_recorder_page.dart';
import 'package:flutter/material.dart';

// TODO: 他のページへの参照が必要な場合は、以下のコメントを解除してパスを修正してください
import 'package:demo_ai_even/views/features/notification/notification_page.dart';
import 'package:demo_ai_even/views/features/text_page.dart';

class FeaturesPage extends StatefulWidget {
  const FeaturesPage({super.key});

  @override
  State<FeaturesPage> createState() => _FeaturesPageSate();
}

class _FeaturesPageSate extends State<FeaturesPage> {
  void _onItemTapped(int index) {
    switch (index) {
      case 0:
        Navigator.push(context, MaterialPageRoute(builder: (context) => const NotificationPage()));
        break;
      case 1:
        Navigator.push(context, MaterialPageRoute(builder: (context) => const TextPage()));
        break;
      case 2:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const AudioRecorderPage()),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final features = [
      'Notification', // Placeholder
      'Text Transfer', // Placeholder
      'USB Audio to Text'
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Features')),
      body: ListView.builder(
        itemCount: features.length,
        itemBuilder: (context, index) {
          return ListTile(
            title: Text(features[index]),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _onItemTapped(index),
          );
        },
      ),
    );
  }
}