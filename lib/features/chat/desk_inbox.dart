/// The background inbox: work the Desk finishes after an answer (the links
/// that match it, a task's report). Read every 30 seconds while the chat is
/// open and once 25 seconds after each answer; read and dismissed marks are
/// kept on this device ([DeskDevice]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'desk_api.dart';
import 'desk_device.dart';

class DeskInbox extends ChangeNotifier {
  DeskInbox({required this.api, required this.device, required this.ownerRef}) {
    device.addListener(notifyListeners);
  }
  final DeskApi api;
  final DeskDevice device;

  /// Who the chat speaks as (the same ref the chat uses).
  final String Function() ownerRef;

  List<InboxEntry> _items = const [];
  Timer? _poll, _after;
  bool _disposed = false, _reading = false;

  /// Newest first, without what the reader dismissed.
  List<InboxEntry> get items => [
    for (final e in _items.reversed)
      if (!device.isDismissed(e.id)) e,
  ];

  bool unread(InboxEntry e) => e.unread && !device.isRead(e.id);
  int get unreadCount => items.where(unread).length;

  bool? _open;

  /// The chat opened or closed: read now, then every 30 seconds while open
  /// and every two minutes while closed, so the Ask pill's badge
  /// ([AskBadge]) shows work that lands while the reader is elsewhere.
  void watch(bool open) {
    if (_disposed || (_open == open && _poll != null)) return;
    _open = open;
    _poll?.cancel();
    refresh();
    _poll = Timer.periodic(
      open ? const Duration(seconds: 30) : const Duration(minutes: 2),
      (_) => refresh(),
    );
  }

  /// An answer finished: its links arrive a little after it.
  void afterAnswer() {
    _after?.cancel();
    _after = Timer(const Duration(seconds: 25), refresh);
  }

  Future<void> refresh() async {
    if (_disposed || _reading) return;
    _reading = true;
    try {
      final next = await api.inbox(ownerRef());
      if (_disposed) return;
      _items = next;
      notifyListeners();
    } finally {
      _reading = false;
    }
  }

  void open(InboxEntry e) => device.markRead(e.id);

  Future<void> dismiss(String id) async {
    device
      ..markRead(id)
      ..dismiss(id);
    await api.deleteInbox(ownerRef(), id);
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _after?.cancel();
    device.removeListener(notifyListeners);
    super.dispose();
  }
}
