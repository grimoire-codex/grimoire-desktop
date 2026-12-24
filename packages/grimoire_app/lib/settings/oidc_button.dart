import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/pick_image.dart';
import 'server_settings.dart';
import 'setting_field.dart';
import 'settings_common.dart';

/// The sign-in button's icon, by the address the settings give it (which
/// changes with the icon).
final oidcIconProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, url) => ref.watch(activeClientProvider)!.oidcButtonIcon(url),
);

/// The single sign-on button as the sign-in page draws it: the admin's
/// colors, corner and icon, and the theme's look for anything left empty.
/// Mirrors the web's OidcLoginButton.
class OidcButton extends StatelessWidget {
  const OidcButton({
    super.key,
    required this.label,
    this.background = '',
    this.textColor = '',
    this.borderColor = '',
    this.radius = '',
    this.icon,
    this.onPressed,
  });

  final String label;
  final String background;
  final String textColor;
  final String borderColor;
  final String radius;
  final Uint8List? icon;

  /// Left out where it is only shown for how it looks.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    Color? color(String v) => switch (hexColor(v)) {
      final int c => Color(c),
      null => null,
    };
    final fg = color(textColor) ?? GrimoireColors.text;
    final corner = BorderRadius.circular((buttonRadius(radius) ?? 8).toDouble());
    final button = Container(
      key: const Key('oidc-button-look'),
      constraints: const BoxConstraints(minHeight: 44, maxWidth: 360),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color(background) ?? GrimoireColors.card,
        borderRadius: corner,
        border: Border.all(color: color(borderColor) ?? GrimoireColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Image.memory(
              icon!,
              width: 20,
              height: 20,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(
              label.trim().isEmpty ? 'Sign in with SSO' : label.trim(),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
    if (onPressed == null) return button;
    return Semantics(
      button: true,
      child: InkWell(onTap: onPressed, borderRadius: corner, child: button),
    );
  }
}

const _colorFields = {
  'oidc_button_bg_color': 'Background color',
  'oidc_button_text_color': 'Text color',
  'oidc_button_border_color': 'Border color',
};

/// The sign-in button's words, colors, corner radius and icon, with a
/// preview that follows each box as it is typed in.
class OidcButtonAppearance extends ConsumerStatefulWidget {
  const OidcButtonAppearance({super.key, this.readOnly = false});

  final bool readOnly;

  @override
  ConsumerState<OidcButtonAppearance> createState() => _OidcButtonAppearanceState();
}

class _OidcButtonAppearanceState extends ConsumerState<OidcButtonAppearance> {
  final _live = <String, String>{};
  bool _iconBusy = false;
  String? _iconError;

  String _value(SettingsResponse s, String key) => _live[key] ?? settingText(s, key);

  void _typed(String key, String value) => setState(() => _live[key] = value);

  Future<void> _icon(Future<SettingsResponse> Function(GrimoireClient c) action) async {
    setState(() {
      _iconBusy = true;
      _iconError = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).run(action);
    if (!mounted) return;
    setState(() {
      _iconBusy = false;
      _iconError = error;
    });
  }

  Future<void> _upload() async {
    final icon = await ref.read(iconPickerProvider)();
    if (icon == null || !mounted) return;
    if (icon.bytes.length > 1024 * 1024) {
      setState(() => _iconError = 'That image is over 1 MB.');
      return;
    }
    await _icon((c) => c.uploadOidcButtonIcon(icon));
  }

  Widget _swatch(SettingsResponse s, String key) {
    final c = hexColor(_value(s, key));
    return Tooltip(
      message: c == null ? 'Theme default' : _value(s, key).trim(),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: c == null ? null : Color(c),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: GrimoireColors.border),
        ),
        child: c == null
            ? const Icon(
                Icons.format_color_reset_outlined,
                size: 16,
                color: GrimoireColors.textMuted,
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(serverSettingsProvider).value;
    if (s == null) return const SizedBox.shrink();
    final iconUrl = s.oidcButtonIconUrl;
    final icon = iconUrl.isEmpty ? null : ref.watch(oidcIconProvider(iconUrl)).value;
    final iconPinned = settingLocked(s, 'oidc_button_icon');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Make the button match your provider\'s own sign-in button: upload its logo and copy '
          'the colors from its branding guidelines. Leave a box empty for the theme\'s look.',
          style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted, height: 1.4),
        ),
        const SizedBox(height: 12),
        SettingTextField(
          key: const ValueKey('oidc_button_text'),
          setting: 'oidc_button_text',
          label: 'Button text',
          hint: 'What the single sign-on button on the sign-in page says.',
          readOnly: widget.readOnly,
          onChanged: (v) => _typed('oidc_button_text', v),
        ),
        Wrap(
          spacing: 16,
          children: [
            for (final e in _colorFields.entries)
              SizedBox(
                width: 236,
                child: SettingTextField(
                  key: ValueKey(e.key),
                  setting: e.key,
                  label: e.value,
                  placeholder: 'Theme default',
                  readOnly: widget.readOnly,
                  validate: (v) => buttonValueError(e.key, v),
                  onChanged: (v) => _typed(e.key, v),
                  trailing: _swatch(s, e.key),
                ),
              ),
            SizedBox(
              width: 236,
              child: SettingTextField(
                key: const ValueKey('oidc_button_radius'),
                setting: 'oidc_button_radius',
                label: 'Corner radius (px)',
                placeholder: 'Theme default',
                readOnly: widget.readOnly,
                validate: (v) => buttonValueError('oidc_button_radius', v),
                onChanged: (v) => _typed('oidc_button_radius', v),
              ),
            ),
          ],
        ),
        Row(
          children: [
            const Text('Icon', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            if (iconPinned) ...[const SizedBox(width: 8), const PinnedTag()],
            if (_iconBusy) ...[
              const SizedBox(width: 8),
              const SizedBox.square(
                dimension: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const Key('oidc-icon-upload'),
              onPressed: iconPinned || widget.readOnly || _iconBusy ? null : _upload,
              icon: const Icon(Icons.upload_outlined, size: 17),
              label: Text(iconUrl.isEmpty ? 'Upload icon' : 'Replace icon'),
            ),
            if (iconUrl.isNotEmpty)
              TextButton.icon(
                key: const Key('oidc-icon-remove'),
                onPressed: iconPinned || widget.readOnly || _iconBusy
                    ? null
                    : () async {
                        if (await confirmAction(
                          context,
                          title: 'Remove the icon?',
                          message: 'The button shows its words only.',
                          action: 'Remove icon',
                        )) {
                          await _icon((c) => c.removeOidcButtonIcon());
                        }
                      },
                icon: const Icon(Icons.delete_outline, size: 17),
                label: const Text('Remove icon'),
              ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.only(top: 5),
          child: Text(
            'PNG, JPEG, WebP, GIF or SVG, up to 1 MB. The server turns it into a small PNG.',
            style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
          ),
        ),
        SettingsError(_iconError == null ? null : 'Not saved - $_iconError'),
        const SizedBox(height: 14),
        const Text('Preview', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: GrimoireColors.bgDeep,
            borderRadius: BorderRadius.circular(8),
          ),
          child: OidcButton(
            label: _value(s, 'oidc_button_text'),
            background: _value(s, 'oidc_button_bg_color'),
            textColor: _value(s, 'oidc_button_text_color'),
            borderColor: _value(s, 'oidc_button_border_color'),
            radius: _value(s, 'oidc_button_radius'),
            icon: icon,
          ),
        ),
      ],
    );
  }
}
