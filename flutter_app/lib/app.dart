/// app.dart - Wrapper layar: menyatukan LoginScreen/HomeScreen dengan
/// sesi (SessionStore) dan invalidasi cache akun saat logout.
library;

import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'features.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'service/api.dart';
import 'service/session_store.dart';
import 'service/debug_log.dart';
import 'store/app_store.dart';
import 'widgets/bank_notification_coordinator.dart';

class LoginWrapper extends StatelessWidget {
  final VoidCallback onLoggedIn;
  const LoginWrapper({super.key, required this.onLoggedIn});

  @override
  Widget build(BuildContext context) {
    return LoginScreen(onSuccess: () async {
      onLoggedIn();
    });
  }
}

class HomeWrapper extends StatelessWidget {
  final VoidCallback onLogout;
  const HomeWrapper({super.key, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final home = HomeScreen(onLogout: () async {
      // Token sudah terbaca saat permintaan dibuat; layar tidak perlu menunggu.
      unawaited(api.logout());
      await SessionStore.instance.clearSession();
      AppStore.instance.invalidate();
      DebugLog.instance.clear();
      onLogout();
    });
    return bankNotificationsAvailable
        ? BankNotificationCoordinator(child: home)
        : home;
  }
}
