import 'package:akunkeuangan_mobile/screens/login_screen.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('status bar icons are light on the green login background',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump(const Duration(seconds: 1));
    expect(SystemChrome.latestStyle, statusBarOn(Brightness.dark));
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);
  });
}
