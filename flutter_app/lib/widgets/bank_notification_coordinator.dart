import 'dart:async';
import 'package:flutter/material.dart';
import '../screens/bank_notifications_screen.dart';
import '../service/bank_notification_service.dart';

/// Show one review sheet for a newly captured item or a notification tap.
/// Merely refreshing the inbox never reopens dismissed drafts.
class BankNotificationCoordinator extends StatefulWidget {
  final Widget child;
  const BankNotificationCoordinator({super.key, required this.child});
  @override
  State<BankNotificationCoordinator> createState() =>
      _BankNotificationCoordinatorState();
}

class _BankNotificationCoordinatorState
    extends State<BankNotificationCoordinator> with WidgetsBindingObserver {
  final _service = BankNotificationService.instance;
  bool _presenting = false;
  bool _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.addListener(_changed);
    unawaited(_service.start());
  }

  @override
  void dispose() {
    _service.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_service.refresh().then((_) => _changed()));
  }

  void _changed() {
    if (!mounted ||
        !_foreground ||
        _presenting ||
        _service.loading ||
        !canUseBankInbox ||
        _service.attentionId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_foreground || _presenting || _service.loading) return;
      final id = _service.consumeAttention();
      if (id == 'inbox') {
        _presenting = true;
        await Navigator.push(context,
            MaterialPageRoute(builder: (_) => const BankNotificationsScreen()));
        _presenting = false;
        return;
      }
      final item =
          _service.items.where((e) => e.id == id && e.isPending).firstOrNull;
      if (item == null) return;
      _presenting = true;
      await showBankNotificationEditor(context, item);
      _presenting = false;
      if (mounted) _changed();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
