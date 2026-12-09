/// The model selects editorial structure; it cannot supply CSS, colors, fonts,
/// widget code, arbitrary embeds or chart scales that hide zero.
class ReportInsight {
  ReportInsight(Map<String, dynamic> data)
      : title = _text(data, 'title'), text = _text(data, 'text'),
        claimIds = _strings(data['claimIds']);
  final String title, text;
  final List<String> claimIds;
}

class ReportPoint {
  ReportPoint(Map<String, dynamic> data)
      : label = _text(data, 'label'), value = _number(data['value']),
        claimIds = _strings(data['claimIds']);
  final String label;
  final double value;
  final List<String> claimIds;
}

class ReportChart {
  ReportChart(Map<String, dynamic> data)
      : id = _text(data, 'id'), kind = _text(data, 'kind'),
        afterSection = _position(data), title = _text(data, 'title'),
        takeaway = _text(data, 'takeaway'), claimIds = _strings(data['claimIds']),
        measure = _text(data, 'measure'), metric = _text(data, 'metric'),
        unit = _text(data, 'unit'), scope = _text(data, 'scope'),
        max = _number(data['max']), points = _objects(data['points']).map(ReportPoint.new).toList() {
    _require(['comparison', 'sequence'].contains(kind) && ['observed', 'model', 'market'].contains(measure));
    _require(['percent', 'count', 'yards', 'points', 'seconds'].contains(unit));
    _require(max > 0 && (unit != 'percent' || max == 100) && points.length >= 2 && points.length <= 8);
    _require(points.every((p) => p.value >= 0 && p.value <= max));
    _require(points.map((p) => p.label).toSet().length == points.length);
  }
  final String id, kind, title, takeaway, measure, metric, unit, scope;
  final int afterSection;
  final double max;
  final List<String> claimIds;
  final List<ReportPoint> points;
  String format(double value) {
    final number = value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
    return unit == 'percent' ? '$number%' : '$number ${unit == 'count' ? '' : unit}'.trim();
  }
}

class ReportMedia {
  ReportMedia(Map<String, dynamic> data)
      : id = _text(data, 'id'), type = _text(data, 'type'),
        afterSection = _position(data), title = _text(data, 'title'),
        sourceId = _text(data, 'sourceId'), relevance = _text(data, 'relevance'),
        imageUrl = data['imageUrl'] == null ? null : reportHttps(data['imageUrl']),
        alt = data['alt'] as String?, caption = data['caption'] as String?, credit = data['credit'] as String?,
        rights = data['rights'] == null ? null : _object(data['rights']) {
    _require(['video', 'image'].contains(type));
    if (type == 'image') {
      _require(imageUrl != null && [alt, caption, credit].every((v) => v != null && v.trim().isNotEmpty));
      _require(rights != null && ['owned', 'licensed', 'public_domain', 'permission'].contains(rights!['basis']));
      reportHttps(rights!['url']);
    } else {
      _require(imageUrl == null && alt == null && caption == null && credit == null && rights == null);
    }
  }
  final String id, type, title, sourceId, relevance;
  final int afterSection;
  final Uri? imageUrl;
  final String? alt, caption, credit;
  final Map<String, dynamic>? rights;
}

class ReportPresentation {
  ReportPresentation(Map<String, dynamic> data, Map<String, dynamic> article)
      : layout = _text(data, 'layout'), focus = ReportInsight(_object(data['focus'])),
        insights = _objects(data['insights']).map(ReportInsight.new).toList(),
        charts = _objects(data['charts']).map(ReportChart.new).toList(),
        chartsUnavailableReason = data['chartsUnavailableReason'] as String?,
        media = _objects(data['media']).map(ReportMedia.new).toList(),
        mediaSearch = _object(data['mediaSearch']) {
    _require(['matchup', 'game_flow', 'turning_point'].contains(layout));
    _require(insights.length >= 2 && insights.length <= 4 && charts.length <= 2 && media.length <= 5);
    _require(charts.isNotEmpty ? chartsUnavailableReason == null :
      chartsUnavailableReason != null && chartsUnavailableReason!.trim().isNotEmpty);
    final sections = article['sections'] as List;
    final claims = _objects(article['claims']);
    final claimIds = claims.map((c) => c['id']).toSet();
    final sources = {for (final s in _objects(article['sources'])) s['id']: s};
    void bound(List<String> ids) => _require(ids.isNotEmpty && ids.every(claimIds.contains));
    for (final insight in [focus, ...insights]) { bound(insight.claimIds); }
    final visualIds = [...charts.map((c) => c.id), ...media.map((m) => m.id)];
    _require(visualIds.toSet().length == visualIds.length);
    for (final chart in charts) {
      _require(chart.afterSection >= -1 && chart.afterSection < sections.length);
      bound(chart.claimIds);
      for (final point in chart.points) { bound(point.claimIds); }
    }
    for (final item in media) {
      _require(item.afterSection >= -1 && item.afterSection < sections.length);
      final source = sources[item.sourceId];
      _require(source != null && source['kind'] == 'web');
      reportHttps(source!['url']);
    }
    for (final (type, key, limit) in [('video', 'videos', 3), ('image', 'images', 2)]) {
      final outcome = _object(mediaSearch[key]);
      _text(outcome, 'note');
      final count = media.where((m) => m.type == type).length;
      _require(['found', 'unavailable'].contains(outcome['status']) && count <= limit);
      _require((outcome['status'] == 'found') == (count > 0));
    }
  }
  final String layout;
  final ReportInsight focus;
  final List<ReportInsight> insights;
  final List<ReportChart> charts;
  final String? chartsUnavailableReason;
  final List<ReportMedia> media;
  final Map<String, dynamic> mediaSearch;
}

Uri reportHttps(dynamic value) {
  _require(value is String && value.length <= 2048);
  final uri = Uri.tryParse(value as String);
  _require(uri != null && uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty);
  return uri!;
}

void _require(bool ok) { if (!ok) throw const FormatException('Invalid report presentation.'); }
Map<String, dynamic> _object(dynamic value) {
  _require(value is Map);
  return Map<String, dynamic>.from(value as Map);
}
List<Map<String, dynamic>> _objects(dynamic value) {
  _require(value is List);
  return (value as List).map(_object).toList();
}
List<String> _strings(dynamic value) {
  _require(value is List && value.every((v) => v is String));
  return List<String>.from(value as List);
}
String _text(Map<String, dynamic> data, String key) {
  _require(data[key] is String && (data[key] as String).trim().isNotEmpty);
  return data[key] as String;
}
double _number(dynamic value) {
  _require(value is num && value.isFinite);
  return (value as num).toDouble();
}
int _position(Map<String, dynamic> data) {
  _require(data['afterSection'] is int);
  return data['afterSection'] as int;
}
