import 'dart:io' show Platform;

/// The phone app: a build running on iOS or Android, not a desktop (where the tests run) and not the web.
bool get phoneBuild => Platform.isIOS || Platform.isAndroid;
