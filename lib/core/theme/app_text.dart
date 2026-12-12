import 'dart:ui' show FontFeature;

/// Fixed-width digits, so distance, ETA and speed do not jitter while they
/// update. Use as `TextStyle(fontFeatures: kTabularFigures)`.
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];
