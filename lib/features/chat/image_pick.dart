/// One image from the reader's device for a question (the gateway takes one
/// per question as `image_data_uri`). The browser's own file chooser on the
/// web; nothing elsewhere.
library;

export 'image_pick_stub.dart'
    if (dart.library.js_interop) 'image_pick_web.dart';

/// The chosen image: its name, type, size and a `data:` URI of it, or
/// [tooLarge] when it is past [maxImageBytes].
typedef PickedImage = ({
  String name,
  String mime,
  int size,
  String dataUri,
  bool tooLarge,
});

/// The largest image a question carries (the gateway takes a 12 MB URI).
const maxImageBytes = 8 * 1024 * 1024;
