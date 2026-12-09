import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'forecast_columns.dart';

/// Requests and replies between the page and the calculation worker cross as
/// JSON, except dense columns. Their storage is transferred, never encoded:
/// no copy of a population is stringified, cloned or parsed on its way.
///
/// Columns sit under `columns`, either on the message itself (a registration)
/// or on its `result` (a decoded population). The JSON carries their shape;
/// the buffers ride beside it in the transfer list.
({JSObject data, JSArray<JSObject> transfer}) encodeForecastMessage(
  Map<String, dynamic> message,
) {
  final result = message['result'];
  final nested = result is Map<String, dynamic> &&
      result['columns'] is ForecastColumns;
  final columns = nested ? result['columns'] : message['columns'];
  final data = JSObject();
  final transfer = <JSObject>[];
  var json = message;
  if (columns is ForecastColumns) {
    // The copy crosses and the sender keeps its own storage, so views held
    // on this side of the boundary are never detached.
    final sent = columns.copy();
    final storage = JSObject();
    storage['margins'] = sent.margins.toJS;
    storage['totals'] = sent.totals.toJS;
    storage['values16'] = sent.values16.toJS;
    storage['values32'] = sent.values32.toJS;
    data['columns'] = storage;
    transfer.addAll([
      sent.margins.buffer.toJS,
      sent.totals.buffer.toJS,
      sent.values16.buffer.toJS,
      sent.values32.buffer.toJS,
    ]);
    json = nested
        ? {
            ...message,
            'result': {...result, 'columns': columns.shape},
          }
        : {...message, 'columns': columns.shape};
  }
  data['json'] = jsonEncode(json).toJS;
  return (data: data, transfer: transfer.toJS);
}

/// The inverse of [encodeForecastMessage]. A bare string is read as a JSON
/// message, so a worker from an earlier release still answers plainly.
Map<String, dynamic> decodeForecastMessage(JSAny? data) {
  if (data.typeofEquals('string')) {
    return jsonDecode((data as JSString).toDart) as Map<String, dynamic>;
  }
  final object = data as JSObject;
  final message =
      jsonDecode((object['json'] as JSString).toDart) as Map<String, dynamic>;
  if (object.has('columns')) {
    final storage = object['columns'] as JSObject;
    final result = message['result'];
    final holder = result is Map<String, dynamic> && result['columns'] is Map
        ? result
        : message;
    holder['columns'] = ForecastColumns.fromShape(
      holder['columns'] as Map<String, dynamic>,
      margins: (storage['margins'] as JSInt16Array).toDart,
      totals: (storage['totals'] as JSInt16Array).toDart,
      values16: (storage['values16'] as JSInt16Array).toDart,
      values32: (storage['values32'] as JSInt32Array).toDart,
    );
  }
  return message;
}
