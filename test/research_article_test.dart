import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/reading_sections.dart';
import 'package:quantlay/features/reading/research_article.dart';
import 'package:quantlay/features/reading/research_report.dart';
import 'package:quantlay/theme.dart';

Map<String, dynamic> fixture() => jsonDecode(
  File('docs/report_templates_v1/rich_report_example.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  for (final layout in ['matchup', 'game_flow', 'turning_point']) {
    for (final dark in [false, true]) {
      testWidgets('$layout uses site tokens on a narrow scaled ${dark ? 'dark' : 'light'} page', (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final data = fixture(); data['presentation']['layout'] = layout;
        // A changed site token must reach every layout without touching report JSON.
        final original = dark ? QuantlayTheme.dark : QuantlayTheme.light;
        final type = original.extension<QuantlayTypeTokens>()!.copyWith(styles: {
          QTypeRole.headline: original.extension<QuantlayTypeTokens>()!.headline.copyWith(fontSize: 31),
        });
        final barTokens = original.extension<QuantlayBarTokens>()!.copyWith(bar: 17);
        final theme = original.copyWith(extensions: [
          ...original.extensions.values.where((e) => e is! QuantlayTypeTokens && e is! QuantlayBarTokens && e is! QuantlaySpacing),
          type, barTokens, const QuantlaySpacing(unit: 5),
        ]);
        await tester.pumpWidget(MaterialApp(theme: theme, home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 900), textScaler: TextScaler.linear(1.6), disableAnimations: true),
          child: Scaffold(body: SingleChildScrollView(child: ResearchArticle(report: ResearchReport(data)))))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(ValueKey('report-layout-$layout')), findsOneWidget);
        expect(find.byType(ReportChartCard), findsNWidgets(2));
        // The column's headline is the report's own site role (QuantlayReportType), never the JSON's.
        final rt = QuantlayReportType.of(tester.element(find.byType(ResearchArticle)));
        expect(tester.widget<Text>(find.text(data['headline'] as String)).style, rt.headline);
        final bar = tester.widget<ReadingBar>(find.byType(ReadingBar).first);
        expect(bar.height, barTokens.bar);
        expect(bar.color, barTokens.neutral);
        expect(find.text('58%'), findsNWidgets(2));
        expect(find.text('What if Dallas leads at halftime?'), findsOneWidget);
      });
    }
  }

  testWidgets('video, inline citation, failed photo and credit links open their actual sources', (tester) async {
    final data = fixture();
    (data['sources'] as List).add({'id': 'media-source', 'kind': 'web', 'title': 'Fixture watch page',
      'url': 'https://example.org/watch', 'publisher': 'Fixture publisher',
      'availableAt': data['cutoff'], 'retrievedAt': data['cutoff']});
    data['presentation']['media'] = [
      {'id': 'video', 'type': 'video', 'afterSection': -1, 'title': 'Related fixture video',
        'sourceId': 'media-source', 'relevance': 'A relevant fixture discussion.'},
      {'id': 'photo', 'type': 'image', 'afterSection': -1, 'title': 'Related fixture photo',
        'sourceId': 'media-source', 'relevance': 'A fixture photo, not a real game image.',
        'imageUrl': 'https://example.org/photo.jpg', 'alt': 'Fixture matchup image',
        'caption': 'Synthetic card', 'credit': 'Fixture photographer',
        'rights': {'basis': 'permission', 'url': 'https://example.org/permission'}},
    ];
    data['presentation']['mediaSearch'] = {
      'videos': {'status': 'found', 'note': 'Test fixture'}, 'images': {'status': 'found', 'note': 'Test fixture'},
    };
    final opened = <Uri>[];
    await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.light, home: Scaffold(body: SingleChildScrollView(
      child: ResearchArticle(report: ResearchReport(data), onOpenLink: opened.add)))));
    await tester.pumpAndSettle();
    // The endnotes at the story's foot open their sources, numbered as the text cites them.
    final citation = find.text('Synthetic fixture data (not a live source)').first;
    await tester.ensureVisible(citation); await tester.tap(citation);
    expect(opened.last.toString(), 'https://example.org/quantlay/synthetic/run.json');
    for (final label in ['Watch at Fixture publisher', 'View photo at source', 'Photo: Fixture photographer', 'Image rights']) {
      await tester.ensureVisible(find.text(label)); await tester.pumpAndSettle();
      await tester.tap(find.text(label));
    }
    expect(opened.skip(1).map((u) => u.toString()), [
      'https://example.org/watch', 'https://example.org/watch', 'https://example.org/watch', 'https://example.org/permission',
    ]);
    expect(tester.takeException(), isNull);
  });

  test('presentation rejects unsafe links, unbound numbers and misleading chart domains', () {
    for (final mutate in <void Function(Map<String, dynamic>)>[
      (p) => p['charts'][0]['max'] = 70,
      (p) => p['charts'][0]['points'][0]['claimIds'] = ['missing'],
      (p) => p['charts'][0]['afterSection'] = 30,
      (p) => p['charts'][0]['points'][0]['value'] = double.nan,
      (p) => p['layout'] = 'custom_html',
    ]) {
      final data = fixture(); mutate(data['presentation'] as Map<String, dynamic>);
      expect(() => ResearchReport(data), throwsFormatException);
    }
  });

  testWidgets('sequence charts expose every exact value without hover', (tester) async {
    final data = fixture();
    data['presentation']['charts'] = [data['presentation']['charts'][0]];
    data['presentation']['charts'][0]['kind'] = 'sequence';
    data['presentation']['charts'][0]['points'] = [
      {'label': 'Pregame', 'value': 58, 'claimIds': ['model']},
      {'label': 'Q1', 'value': 65, 'claimIds': ['model']},
      {'label': 'Halftime', 'value': 46, 'claimIds': ['model']},
    ];
    await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.dark, home: Scaffold(body: SingleChildScrollView(
      child: ResearchArticle(report: ResearchReport(data))))));
    await tester.pumpAndSettle();
    for (final value in ['58%', '65%', '46%']) { expect(find.text(value), findsOneWidget); }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the story opens on a drop cap, and its superscripts open their sources', (tester) async {
    final data = fixture();
    final opened = <Uri>[];
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.light, home: Scaffold(body: SingleChildScrollView(
      child: ResearchArticle(report: ResearchReport(data), onOpenLink: opened.add)))));
    await tester.pumpAndSettle();
    final first = ((data['sections'] as List).first['paragraphs'] as List).first['text'] as String;
    final rt = QuantlayReportType.of(tester.element(find.byType(ResearchArticle)));
    final cap = find.text(first.characters.first);
    expect(cap, findsOneWidget, reason: 'the first letter set apart');
    expect(tester.widget<Text>(cap).style?.color, rt.dropCap.color);
    final mark = find.bySemanticsLabel(RegExp(r'^Source 1: ')).first;
    await tester.ensureVisible(mark);
    await tester.tap(mark);
    expect(opened.single.toString(), 'https://example.org/quantlay/synthetic/run.json');
    handle.dispose();
    expect(tester.takeException(), isNull);
  });

  for (final (width, rail) in const [(1300.0, true), (390.0, false)]) {
    testWidgets('$width wide, the numbers and editions ${rail ? 'in a rail beside the column' : 'after the byline'}', (tester) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = fixture();
      await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.light, home: Scaffold(body: SingleChildScrollView(
        child: ResearchArticle(
          report: ResearchReport(data),
          numbers: (context, rail) => SizedBox(key: ValueKey('numbers-$rail'), height: 40),
          editions: (context, rail) => SizedBox(key: ValueKey('editions-$rail'), height: 40),
        )))));
      await tester.pumpAndSettle();
      final numbers = find.byKey(ValueKey('numbers-$rail'));
      expect(numbers, findsOneWidget);
      final headline = find.text(data['headline'] as String);
      if (rail) {
        expect(tester.getTopLeft(numbers).dx, greaterThan(tester.getTopRight(headline).dx));
        expect(tester.getSize(numbers).width, ResearchArticle.railWidth);
      } else {
        expect(tester.getTopLeft(numbers).dy, greaterThan(tester.getBottomLeft(headline).dy));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
