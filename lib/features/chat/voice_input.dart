import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../platform/quantlay_config.dart';
import 'voice_capture.dart';

/// Why a clip came back without words, in the reader's terms.
enum VoiceFailure {
  /// The mic was refused, or this browser cannot record.
  noMic('The mic is off for this site. Allow it in the browser to speak a question.'),

  /// Nothing was said, or it could not be made out.
  unheard('Didn’t catch that. Try again a little closer to the mic.'),

  /// A lot of clips in a short time.
  busy('A lot of clips in a short time. Try again in a few minutes.'),

  /// The speech-to-text service did not answer.
  offline('Voice isn’t reachable right now. Type your question instead.');

  const VoiceFailure(this.words);
  final String words;
}

/// The chat mic's words (owner 2026-09-30): a clip goes to the session
/// server's `/api/voice/transcribe`, which hands it to Whisper on spark3
/// and returns only the text. Nothing is kept on either side; asking still
/// counts only when the question is sent.
abstract final class VoiceInput {
  /// Next to the chat on the site's own origin (`/api/chat` →
  /// `/api/voice/transcribe`); none when the chat talks to a gateway
  /// directly, which has no voice route.
  static Uri? get endpoint {
    final chat = QuantlayConfig.chat;
    if (chat == null) return null;
    final path = chat.path.replaceFirst(RegExp(r'/+$'), '');
    if (!path.endsWith('/api/chat')) return null;
    return chat.replace(
      path: '${path.substring(0, path.length - 'chat'.length)}voice/transcribe',
      query: null,
    );
  }

  /// Whether the mic can be offered here at all.
  static bool get available => endpoint != null && voiceSupported;

  /// The clip's words, or a [VoiceFailure].
  static Future<String> transcribe(VoiceClip clip, {http.Client? client}) async {
    final url = endpoint;
    if (url == null) throw VoiceFailure.offline;
    final http.Response response;
    final c = client ?? http.Client();
    try {
      response = await c
          .post(url, headers: {'Content-Type': clip.mime}, body: clip.bytes)
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw VoiceFailure.offline;
    } finally {
      if (client == null) c.close();
    }
    if (response.statusCode == 429) throw VoiceFailure.busy;
    if (response.statusCode == 413 || response.statusCode == 422) {
      throw VoiceFailure.unheard;
    }
    if (response.statusCode != 200) throw VoiceFailure.offline;
    final body = jsonDecode(response.body);
    final text = body is Map ? (body['text'] as String? ?? '').trim() : '';
    if (text.isEmpty) throw VoiceFailure.unheard;
    return text;
  }
}
