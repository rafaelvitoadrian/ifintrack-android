import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

/// Flutter supplies this from --flavor; no separate flag to forget during build.
/// Unflavored widget tests retain the existing feature-complete behavior.
/// iOS does not let apps read notifications of other apps.
bool get bankNotificationsAvailable =>
    appFlavor != 'basic' && defaultTargetPlatform != TargetPlatform.iOS;
