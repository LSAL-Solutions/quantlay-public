import 'dart:async';

import 'package:flutter/material.dart';

import '../../../theme.dart';
import '../voice_capture.dart';
import '../voice_input.dart';

/// The composer's mic (assistant-ui's mobile composer, owner 2026-09-30:
/// "connect that to the mic"): tap to speak, tap again to stop; the words
/// go into the field, never straight to the Desk, so the reader can check
/// them before sending. While it listens it shows the seconds and a stop;
/// while Whisper works, a small progress ring. A clip stops itself at a
/// minute. Failures are said in a line under the field, never an alarm.
class VoiceButton extends StatefulWidget {
  const VoiceButton({
    super.key,
    required this.onText,
    this.onState,
    this.start = startVoice,
    this.transcribe = VoiceInput.transcribe,
  });
  final ValueChanged<String> onText;

  /// Told when listening starts and stops, so the field can say so.
  final ValueChanged<bool>? onState;
  final Future<VoiceRecording?> Function() start;
  final Future<String> Function(VoiceClip clip) transcribe;

  static const maxSeconds = 60;

  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

enum _Phase { idle, listening, working }

class _VoiceButtonState extends State<VoiceButton> {
  _Phase phase = _Phase.idle;
  VoiceRecording? recording;
  Timer? tick;
  int seconds = 0;

  @override
  void dispose() {
    tick?.cancel();
    recording?.cancel();
    super.dispose();
  }

  void _say(VoiceFailure failure) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(failure.words)));
  }

  Future<void> _begin() async {
    final r = await widget.start();
    if (!mounted) {
      r?.cancel();
      return;
    }
    if (r == null) return _say(VoiceFailure.noMic);
    recording = r;
    seconds = 0;
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => seconds++);
      if (seconds >= VoiceButton.maxSeconds) _finish();
    });
    setState(() => phase = _Phase.listening);
    widget.onState?.call(true);
  }

  Future<void> _finish() async {
    tick?.cancel();
    final r = recording;
    recording = null;
    if (r == null) return;
    setState(() => phase = _Phase.working);
    widget.onState?.call(false);
    try {
      final clip = await r.stop();
      if (clip == null) throw VoiceFailure.unheard;
      final text = await widget.transcribe(clip);
      if (mounted) widget.onText(text);
    } on VoiceFailure catch (failure) {
      if (mounted) _say(failure);
    } catch (_) {
      if (mounted) _say(VoiceFailure.offline);
    } finally {
      if (mounted) setState(() => phase = _Phase.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    return switch (phase) {
      _Phase.idle => IconButton(
        key: const ValueKey('composer-mic'),
        tooltip: 'Speak your question',
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        onPressed: _begin,
        icon: Icon(Icons.mic_none, size: 20, color: scheme.onSurfaceVariant),
      ),
      _Phase.listening => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '0:${seconds.toString().padLeft(2, '0')}',
            key: const ValueKey('composer-mic-seconds'),
            style: context.qlType.caption.copyWith(
              color: scheme.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          IconButton(
            key: const ValueKey('composer-mic-stop'),
            tooltip: 'Stop and add the words',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: _finish,
            icon: Icon(Icons.stop_circle_outlined, size: 22, color: scheme.primary),
          ),
        ],
      ),
      _Phase.working => SizedBox.square(
        key: const ValueKey('composer-mic-working'),
        dimension: 32,
        child: Center(
          child: SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary),
          ),
        ),
      ),
    };
  }
}
