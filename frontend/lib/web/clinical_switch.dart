import 'package:flutter/material.dart';

/// Matches Flutter's adaptive switch tint on each platform.
Switch clinicalSwitch(
  BuildContext context, {
  required bool value,
  required Color tint,
  required ValueChanged<bool>? onChanged,
}) {
  final platform = Theme.of(context).platform;
  final apple = platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  return Switch.adaptive(
    value: value,
    activeThumbColor: apple ? null : tint,
    activeTrackColor: apple ? tint : null,
    onChanged: onChanged,
  );
}
