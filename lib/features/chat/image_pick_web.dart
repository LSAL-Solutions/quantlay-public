import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'image_pick.dart';

/// Opens the browser's file chooser for one image and reads it as a
/// `data:` URI. Null when the reader closes the chooser without one.
Future<PickedImage?> pickImage() {
  final done = Completer<PickedImage?>();
  void finish(PickedImage? value) {
    if (!done.isCompleted) done.complete(value);
  }

  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*';
  input.onchange = ((web.Event _) {
    final file = input.files?.item(0);
    if (file == null) return finish(null);
    if (file.size > maxImageBytes) {
      return finish((
        name: file.name,
        mime: file.type,
        size: file.size,
        dataUri: '',
        tooLarge: true,
      ));
    }
    final reader = web.FileReader();
    reader.onload = ((web.Event _) {
      final uri = reader.result?.dartify();
      finish(
        uri is String
            ? (
                name: file.name,
                mime: file.type,
                size: file.size,
                dataUri: uri,
                tooLarge: false,
              )
            : null,
      );
    }).toJS;
    reader.onerror = ((web.Event _) => finish(null)).toJS;
    reader.readAsDataURL(file);
  }).toJS;
  input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);
  input.click();
  return done.future;
}
