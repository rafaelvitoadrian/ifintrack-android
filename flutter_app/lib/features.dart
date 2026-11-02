import 'package:flutter/services.dart' show appFlavor;

/// Flutter supplies this from --flavor; no separate flag to forget during build.
/// Unflavored widget tests retain the existing feature-complete behavior.
const bankNotificationsAvailable = appFlavor != 'basic';
