import 'dart:convert';
import 'package:http/http.dart' as http;

class OpenaiService {
  final String _apiKey;
  static const String _apiUrl = 'https://api.openai.com/v1/audio/transcriptions';

  OpenaiService({required String apiKey}) : _apiKey = apiKey;

  Future<String> transcribeAudio(String filePath) async {
    if (_apiKey.isEmpty) {
      throw Exception('OpenAI API key is not set.');
    }

    try {
      var request = http.MultipartRequest('POST', Uri.parse(_apiUrl));

      // Add headers
      request.headers['Authorization'] = 'Bearer $_apiKey';

      // Add fields
      request.fields['model'] = 'whisper-1';

      // Add file
      request.files.add(await http.MultipartFile.fromPath('file', filePath));

      var response = await request.send();

      if (response.statusCode == 200) {
        final responseBody = await response.stream.bytesToString();
        final decoded = jsonDecode(responseBody);
        return decoded['text'];
      } else {
        final errorBody = await response.stream.bytesToString();
        throw Exception('Failed to transcribe audio. Status: ${response.statusCode}, Body: $errorBody');
      }
    } catch (e) {
      rethrow;
    }
  }
}