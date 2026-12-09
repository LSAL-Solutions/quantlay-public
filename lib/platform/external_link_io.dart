import 'package:url_launcher/url_launcher.dart';

/// A phone opens an https link outside the app (its browser, or the app that
/// owns the link, as ESPN's video pages do): the stub opened nothing.
void openExternalLink(Uri uri) {
  if (uri.scheme == 'https') {
    launchUrl(uri, mode: LaunchMode.externalApplication).ignore();
  }
}
