/// The chat mic's recorder (owner 2026-09-30: "we have a whisper model,
/// connect that to the mic"): the browser's MediaRecorder on the web (webm
/// and Opus where the browser has them, mp4 on Safari); nothing elsewhere.
library;

import 'dart:typed_data';

export 'voice_capture_stub.dart'
    if (dart.library.js_interop) 'voice_capture_web.dart';

/// A recorded clip: its bytes and the type the browser recorded it as.
typedef VoiceClip = ({Uint8List bytes, String mime});

/// A recording in progress: [stop] ends it and hands back the clip (null
/// when nothing was heard); [cancel] ends it and drops it.
abstract interface class VoiceRecording {
  Future<VoiceClip?> stop();
  void cancel();
}
