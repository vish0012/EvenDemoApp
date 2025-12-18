import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class OpenaiService {
  final String apiKey;

  OpenaiService({required this.apiKey});

  // Uses: POST /v1/audio/transcriptions (multipart form)
  Future<String> transcribeAudio({
    required String filePath,
    String model = "whisper-1",
    String responseFormat = "text",
    String? language,
    String? prompt,
  }) async {
    if (apiKey.isEmpty) {
      throw Exception("OPENAI_API_KEY is empty");
    }

    final file = File(filePath);
    if (!await file.exists()) {
      throw Exception("Audio file not found: $filePath");
    }

    final uri = Uri.parse("https://api.openai.com/v1/audio/transcriptions");
    final request = http.MultipartRequest("POST", uri);

    request.headers["Authorization"] = "Bearer $apiKey";

    request.fields["model"] = model;
    request.fields["response_format"] = responseFormat; // "text" or "json"
    if (language != null && language.trim().isNotEmpty) {
      request.fields["language"] = language.trim();
    }
    if (prompt != null && prompt.trim().isNotEmpty) {
      request.fields["prompt"] = prompt.trim();
    }

    final bytes = await file.readAsBytes();
    request.files.add(
      http.MultipartFile.fromBytes(
        "file",
        bytes,
        filename: file.uri.pathSegments.last,
        contentType: MediaType("audio", "mp4"), // works for .m4a containers
      ),
    );

    final streamed = await request.send();
    final body = await streamed.stream.bytesToString();

    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      // OpenAI returns JSON error bodies
      try {
        final decoded = jsonDecode(body);
        throw Exception("OpenAI error (${streamed.statusCode}): ${decoded["error"] ?? decoded}");
      } catch (_) {
        throw Exception("OpenAI error (${streamed.statusCode}): $body");
      }
    }

    // response_format="text" returns plain text body
    if (responseFormat == "text") return body;

    // response_format="json" returns {"text": "..."}
    final decoded = jsonDecode(body);
    return (decoded["text"] ?? "").toString();
  }
}