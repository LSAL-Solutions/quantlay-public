import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme.dart';
import 'brand_stamps.dart';

/// A wordmark asset's key: the content-stamped file the exporter wrote for
/// it, so a regenerated mark is a new file and no browser keeps an old one.
/// (A query on the key would not do: Flutter sends asset keys to the engine
/// as URL paths, and the `?` would be encoded away from the file.)
String brandAsset(String name) => brandAssets[name] ?? 'assets/brand/$name';

enum WordmarkTreatment { fan, exponent, upperRight, vertical, slash }

/// The wordmark's optical cuts. The letters ride the same field the lattice
/// bends to, baked into the outlines at full, half or no displacement
/// (`scripts/export_brand.py`); the cut is chosen by the size the lockup is
/// drawn at, the way the type chooses its optical size. The warp never
/// animates: a cut changes only when the size crosses a step.
enum WordmarkCut {
  /// The splash, the resting page header: the mark as the subject.
  hero('quantlay-wordmark.svg', 'quantlay-wordmark-field.svg'),

  /// Half the displacement: enough that the mark belongs to its field, not
  /// enough to read as a wobble.
  medium('quantlay-wordmark-medium.svg', 'quantlay-wordmark-field-medium.svg'),

  /// None: at app-bar size the warp is invisible and only makes the letters
  /// look slightly off, so it comes out rather than being scaled down.
  appBar(
    'quantlay-wordmark-app-bar.svg',
    'quantlay-wordmark-field-app-bar.svg',
  );

  const WordmarkCut(this.letters, this.field);
  final String letters, field;

  /// The lockup's height is 170/560 of its width. The app-bar cut is the
  /// board's 24 px mark; the site's own bars draw the lockup at 44 to 49 px,
  /// which is a page header's size and takes the half cut.
  static WordmarkCut forWidth(double width) {
    final height = width * 170 / 560;
    return height < 32
        ? appBar
        : height < 150
        ? medium
        : hero;
  }
}

class QuantlayWordmark extends StatelessWidget {
  const QuantlayWordmark({
    super.key,
    required this.width,
    this.treatment = WordmarkTreatment.fan,
    this.scale = 1,
    this.cut,
  });
  final double width;
  final WordmarkTreatment treatment;

  /// The optical cut; by default the one for the size it is drawn at.
  final WordmarkCut? cut;

  /// Scales the whole lockup, logo group included.
  final double scale;
  @override
  Widget build(BuildContext context) {
    if (treatment == WordmarkTreatment.fan) {
      return Semantics(
        header: true,
        label: 'Quantlay',
        excludeSemantics: true,
        child: _WordmarkArtwork(
          width: width * scale,
          cut: cut ?? WordmarkCut.forWidth(width * scale),
        ),
      );
    }
    final base = QuantlayTypography.wordmark(
      Theme.of(context),
      width,
      scale: scale,
    ).copyWith(color: context.qlNav.inactive);
    final classifier = QuantlayTypography.classifier(
      Theme.of(context),
      width,
      scale: scale,
    ).copyWith(color: context.qlNav.selectedLabel);
    final word = Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'Quant'),
          TextSpan(text: 'lay', style: QuantlayTypography.openWordmark(base)),
        ],
      ),
      style: base,
    );
    final sports = Text(
      treatment == WordmarkTreatment.slash ? '/SPORTS' : 'SPORTS',
      style: classifier,
    );
    Widget result;
    switch (treatment) {
      case WordmarkTreatment.fan:
        throw StateError('Fan treatment is rendered above.');
      case WordmarkTreatment.exponent:
        result = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            word,
            Padding(
              padding: EdgeInsets.only(
                left: 6 * scale,
                top: scale * (width < 600 ? 6 : 13),
              ),
              child: sports,
            ),
          ],
        );
      case WordmarkTreatment.upperRight:
        result = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [sports, word],
        );
      case WordmarkTreatment.vertical:
        result = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            word,
            const SizedBox(width: 8),
            Text('S\nP\nO\nR\nT\nS', style: classifier),
          ],
        );
      case WordmarkTreatment.slash:
        result = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            word,
            Padding(
              padding: const EdgeInsets.only(left: 10, bottom: 8),
              child: sports,
            ),
          ],
        );
    }
    return Semantics(
      header: true,
      label: 'Quantlay Sports',
      excludeSemantics: true,
      child: result,
    );
  }
}

/// Stable mapper equality lets flutter_svg reuse the outlined artwork in every
/// header; theme changes replace neutral ink, teal paths and the clay core.
class _BrandColors extends ColorMapper {
  const _BrandColors(this.ink, this.accent, this.core);
  final Color ink, accent, core;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    final mapped = switch (color.toARGB32() & 0x00ffffff) {
      0xeee8de => ink,
      0x9bd4cf => accent,
      0xf5b59f => core,
      _ => color,
    };
    return mapped.withValues(alpha: mapped.a * color.a);
  }

  @override
  bool operator ==(Object other) =>
      other is _BrandColors &&
      ink == other.ink &&
      accent == other.accent &&
      core == other.core;
  @override
  int get hashCode => Object.hash(ink, accent, core);
}

class _WordmarkArtwork extends StatefulWidget {
  const _WordmarkArtwork({required this.width, required this.cut});
  final double width;
  final WordmarkCut cut;
  @override
  State<_WordmarkArtwork> createState() => _WordmarkArtworkState();
}

class _WordmarkArtworkState extends State<_WordmarkArtwork> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final colors = _BrandColors(
      context.qlNav.inactive,
      context.qlScheme.primary,
      context.qlNav.selectedLabel,
    );
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: SizedBox(
        width: widget.width,
        height: widget.width * 170 / 560,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  key: const ValueKey('wordmark-hover-field'),
                  opacity: hovered ? 1 : 0,
                  duration: context.qlMotion,
                  child: SvgPicture.asset(
                    brandAsset(widget.cut.field),
                    colorMapper: colors,
                    allowDrawingOutsideViewBox: true,
                    clipBehavior: Clip.none,
                  ),
                ),
              ),
            ),
            SvgPicture.asset(
              brandAsset(widget.cut.letters),
              width: widget.width,
              height: widget.width * 170 / 560,
              colorMapper: colors,
            ),
          ],
        ),
      ),
    );
  }
}
