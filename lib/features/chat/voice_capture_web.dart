import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'voice_capture.dart';

/// The types tried in order: Opus in webm (Chrome, Firefox, Android), then
/// mp4 (Safari on iPhone and Mac). Whisper on spark3 reads all of them.
const _types = [
  'audio/webm;codecs=opus',
  'audio/webm',
  'audio/mp4',
  'audio/ogg;codecs=opus',
];

bool get voiceSupported {
  final media = web.window.navigator.getProperty<JSAny?>('mediaDevices'.toJS);
  return media != null && web.window.has('MediaRecorder');
}

/// Asks for the mic (the browser's own prompt the first time) and starts
/// recording; null when the reader says no or the browser cannot record.
Future<VoiceRecording?> startVoice() async {
  if (!voiceSupported) return null;
  try {
    final stream = await web.window.navigator.mediaDevices
        .getUserMedia(web.MediaStreamConstraints(audio: true.toJS))
        .toDart;
    final type = _types.firstWhere(
      (t) => web.MediaRecorder.isTypeSupported(t),
      orElse: () => '',
    );
    final recorder = type.isEmpty
        ? web.MediaRecorder(stream)
        : web.MediaRecorder(stream, web.MediaRecorderOptions(mimeType: type));
    final recording = _WebRecording(stream, recorder, type);
    recorder.ondataavailable = ((web.BlobEvent e) {
      if (e.data.size > 0) recording.chunks.add(e.data);
    }).toJS;
    recorder.start();
    return recording;
  } catch (_) {
    return null;
  }
}

class _WebRecording implements VoiceRecording {
  _WebRecording(this.stream, this.recorder, this.type);
  final web.MediaStream stream;
  final web.MediaRecorder recorder;
  final String type;
  final chunks = <web.Blob>[];

  void _release() {
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  @override
  Future<VoiceClip?> stop() async {
    final stopped = Completer<void>();
    recorder.onstop = ((web.Event _) {
      if (!stopped.isCompleted) stopped.complete();
    }).toJS;
    if (recorder.state != 'inactive') recorder.stop();
    await stopped.future.timeout(const Duration(seconds: 3), onTimeout: () {});
    _release();
    if (chunks.isEmpty) return null;
    final mime = recorder.mimeType.isNotEmpty
        ? recorder.mimeType
        : (type.isNotEmpty ? type : 'audio/webm');
    final blob = web.Blob(chunks.toJS, web.BlobPropertyBag(type: mime));
    final buffer = await blob.arrayBuffer().toDart;
    return (bytes: buffer.toDart.asUint8List(), mime: mime);
  }

  @override
  void cancel() {
    if (recorder.state != 'inactive') recorder.stop();
    chunks.clear();
    _release();
  }
}
