import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// What a crawler, a link preview and the browser tab read before the app
/// starts (audit 2026-10-12: the tab said "NFL game simulator", the
/// description "Explore every way the game can go", there were no card tags,
/// and /robots.txt and /sitemap.xml answered with the app's own HTML).
void main() {
  final index = File('web/index.html').readAsStringSync();
  String meta(String attribute, String name) {
    final match = RegExp(
      '<meta $attribute="$name" content="([^"]*)"',
    ).firstMatch(index);
    expect(match, isNotNull, reason: '$attribute=$name');
    return match!.group(1)!;
  }

  final title = RegExp('<title>([^<]*)</title>').firstMatch(index)!.group(1)!;

  test('the tab, the app and the cards say what the page says', () {
    expect(title, contains('from the players up'));
    expect(title, isNot(contains('simulator')));
    // Flutter sets document.title from the app's title: they must agree.
    expect(File('lib/main.dart').readAsStringSync(), contains("title: '$title'"));
    final description = meta('name', 'description');
    expect(description, startsWith('See how likely every player line is'));
    expect(meta('property', 'og:title'), title);
    expect(meta('property', 'og:description'), description);
    expect(meta('property', 'og:url'), 'https://quantlay.world/');
    expect(meta('property', 'og:type'), 'website');
    // A large card, the site's own ground, wordmark and claim (owner
    // 2026-10-17, the polish pass).
    expect(meta('name', 'twitter:card'), 'summary_large_image');
    expect(meta('name', 'twitter:image'), meta('property', 'og:image'));
    expect(index, contains('<link rel="canonical" href="https://quantlay.world/">'));
    final manifest = jsonDecode(File('web/manifest.json').readAsStringSync()) as Map;
    expect(manifest['description'], startsWith('See how likely every player line is'));
  });

  test('the card image is a 1200 by 630 card the site serves', () {
    final image = meta('property', 'og:image');
    expect(image, startsWith('https://quantlay.world/'));
    final file = File('web/${image.replaceFirst('https://quantlay.world/', '')}');
    expect(file.existsSync(), isTrue);
    // The PNG's own size, read from its header, matches what the tags say.
    final header = ByteData.sublistView(file.readAsBytesSync(), 16, 24);
    expect(header.getUint32(0), 1200);
    expect(header.getUint32(4), 630);
    expect(meta('property', 'og:image:width'), '1200');
    expect(meta('property', 'og:image:height'), '630');
    expect(meta('property', 'og:image:alt'), isNotEmpty);
  });

  test('robots.txt allows the site and names the sitemap; the sitemap lists it', () {
    final robots = File('web/robots.txt').readAsStringSync();
    expect(robots, contains('User-agent: *'));
    expect(robots, contains('Allow: /'));
    expect(robots, contains('Sitemap: https://quantlay.world/sitemap.xml'));
    final sitemap = File('web/sitemap.xml').readAsStringSync();
    expect(sitemap, contains('<loc>https://quantlay.world/</loc>'));
    expect(sitemap, contains('http://www.sitemaps.org/schemas/sitemap/0.9'));
  });
}
