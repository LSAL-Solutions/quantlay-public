import 'voice_capture.dart';

/// No recorder away from the browser.
bool get voiceSupported => false;

Future<VoiceRecording?> startVoice() async => null;
