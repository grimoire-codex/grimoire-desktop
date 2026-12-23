import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

bool get _apple => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => true,
  _ => false,
};

/// [key] with the key shortcuts use here: ⌘ on Apple's systems, else Ctrl.
SingleActivator shortcut(LogicalKeyboardKey key) =>
    SingleActivator(key, meta: _apple, control: !_apple);

/// That shortcut as text, `⌘B` or `Ctrl+B`.
String shortcutText(String letter) => _apple ? '⌘$letter' : 'Ctrl+$letter';

/// A tooltip that names its shortcut, where there is a keyboard to use it on.
String withShortcut(String label, String letter) => switch (defaultTargetPlatform) {
  TargetPlatform.android || TargetPlatform.iOS => label,
  _ => '$label (${shortcutText(letter)})',
};
