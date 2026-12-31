import 'package:akunkeuangan_mobile/features.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bank notifications exist on Android only', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(bankNotificationsAvailable, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(bankNotificationsAvailable, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });
}
