import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<(String, String)?> pickDataset() {
  final result = Completer<(String, String)?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.csv,.json,text/csv,application/json';
  input.style.display = 'none';
  web.document.body!.append(input);
  void finish((String, String)? value) {
    input.remove();
    if (!result.isCompleted) result.complete(value);
  }

  Future<void> read() async {
    final file = input.files?.item(0);
    if (file == null) {
      finish(null);
      return;
    }
    if (file.size > 512 * 1024) {
      input.remove();
      result.completeError(const FormatException('Use a file up to 512 KB.'));
      return;
    }
    try {
      final text = await file.text().toDart;
      finish((file.name, text.toDart));
    } catch (e) {
      input.remove();
      if (!result.isCompleted) result.completeError(e);
    }
  }

  input.addEventListener(
    'cancel',
    ((web.Event _) {
      finish(null);
    }).toJS,
  );
  input.addEventListener(
    'change',
    ((web.Event _) {
      unawaited(read());
    }).toJS,
  );
  input.click();
  return result.future;
}
