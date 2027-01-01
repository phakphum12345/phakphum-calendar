import 'dart:convert';
import 'dart:io';

/// Talks to a local Ollama server. No API key, nothing leaves the machine.
class AiSupportOllamaClient {
  const AiSupportOllamaClient({
    this.baseUrl = 'http://127.0.0.1:11434',
    this.model = 'scb10x/typhoon2.5-qwen3-4b:latest',
  });

  final String baseUrl;
  final String model;

  Future<String?> ask(List<({String role, String content})> history) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await http.postUrl(Uri.parse('$baseUrl/api/chat'));
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'model': model,
          'stream': false,
          'messages': [
            {
              'role': 'system',
              'content':
                  'คุณคือผู้ช่วยเรื่องตารางเวรและปฏิทินเวร ตอบเป็นภาษาไทย '
                  'สั้น ตรงประเด็น ไม่แต่งข้อมูลเวรที่ไม่มีในบทสนทนา '
                  'และไม่สั่งซิงก์หรือแก้ไขข้อมูลแทนผู้ใช้',
            },
            for (final turn in history)
              {'role': turn.role, 'content': turn.content},
          ],
        }),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 120),
      );
      if (response.statusCode != 200) return null;
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final message = decoded['message'] as Map<String, dynamic>?;
      final content = (message?['content'] as String?)?.trim();
      return (content == null || content.isEmpty) ? null : content;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  /// Load the model into memory so the first reply is not the slow one.
  Future<void> warmUp() async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await http.postUrl(Uri.parse('$baseUrl/api/generate'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'model': model, 'keep_alive': '30m'}));
      final response = await request.close();
      await response.drain<void>();
    } catch (_) {
      // Ollama not running; ask() will fall back to local answers.
    } finally {
      http.close(force: true);
    }
  }
}
