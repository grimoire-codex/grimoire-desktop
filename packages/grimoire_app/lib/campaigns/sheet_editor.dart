import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'sheet_form.dart';

/// Fills in a member's form-fillable PDF sheet on the page itself.
///
/// Each page is drawn without its form fields, and the fields are laid over it
/// as the app's own text boxes, check boxes, radio buttons and pickers, where
/// the PDF puts them. Saving writes the values into a copy of the PDF and
/// uploads it in place of the old one. Pops true once saved. Mirrors the web's
/// `PdfSheetEditor.tsx`, which does the same with pdf.js.
class SheetEditor extends ConsumerStatefulWidget {
  const SheetEditor({
    super.key,
    required this.campaignId,
    required this.memberId,
    required this.name,
  });

  final String campaignId;
  final String memberId;

  /// Whose sheet, for the title.
  final String name;

  @override
  ConsumerState<SheetEditor> createState() => _SheetEditorState();
}

typedef _Loaded = ({Uint8List pdf, String filename, SheetForm form});

class _SheetEditorState extends ConsumerState<SheetEditor> {
  late Future<_Loaded> _loading = _load();
  _Loaded? _sheet;
  Map<String, Object> _original = const {};
  final _values = <String, Object>{};
  final _text = <String, TextEditingController>{};
  final _pages = <int, Future<ui.Image>>{};

  /// The width pages are drawn at, in pixels, fixed when first laid out.
  int? _pixelWidth;
  bool _saving = false;
  String? _error;

  /// Pages are shown at most this wide, like the web's editor.
  static const _maxPageWidth = 820.0;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    for (final page in _pages.values) {
      page.then((image) => image.dispose(), onError: (_) {});
    }
    super.dispose();
  }

  Future<_Loaded> _load() async {
    final client = ref.read(activeClientProvider);
    if (client == null) throw StateError('No server is open');
    final file = await client.campaignMemberSheet(widget.campaignId, widget.memberId);
    final form = await ref.read(sheetFormEngineProvider).read(file.bytes);
    final loaded = (pdf: file.bytes, filename: file.filename ?? 'character-sheet.pdf', form: form);
    _original = form.values();
    _values.addAll(_original);
    for (final f in form.fields) {
      if (f.kind == SheetFieldKind.text) {
        _text.putIfAbsent(f.name, () => TextEditingController(text: '${_original[f.name]}'));
      }
    }
    // The footer's Save button waits on this too.
    if (mounted) setState(() => _sheet = loaded);
    return loaded;
  }

  Map<String, Object> get _current => {
    ..._values,
    for (final MapEntry(:key, :value) in _text.entries) key: value.text,
  };

  bool get _dirty => changedValues(_original, _current).isNotEmpty;

  Future<void> _close() async {
    if (_dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave without saving?'),
          content: const Text('What you filled in here is lost.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              key: const Key('discard'),
              style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    if (mounted) Navigator.pop(context, false);
  }

  Future<void> _save() async {
    final sheet = _sheet;
    final client = ref.read(activeClientProvider);
    if (sheet == null || client == null || _saving) return;
    final changed = changedValues(_original, _current);
    if (changed.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final filled = await ref.read(sheetFormEngineProvider).fill(sheet.pdf, changed);
      if (filled.length > maxSheetBytes) {
        throw const GrimoireException('The filled sheet is over the 15 MB limit.');
      }
      await client.uploadCampaignMemberSheet(
        widget.campaignId,
        widget.memberId,
        Upload(filled, filename: sheet.filename, contentType: 'application/pdf'),
      );
      if (mounted) Navigator.pop(context, true);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } catch (e) {
      if (mounted) setState(() => _error = "The sheet couldn't be filled in: $e");
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<ui.Image> _page(int index) => _pages[index] ??= ref
      .read(sheetFormEngineProvider)
      .renderPage(_sheet!.pdf, index, pixelWidth: _pixelWidth!);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Dialog(
      key: const Key('sheet-editor'),
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: _maxPageWidth + 80,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
              child: Row(
                children: [
                  Expanded(child: Text('${widget.name}’s sheet', style: text.titleMedium)),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _saving ? null : _close,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: FutureBuilder<_Loaded>(
                future: _loading,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return ErrorMessage(
                      error: snapshot.error!,
                      onRetry: () => setState(() => _loading = _load()),
                    );
                  }
                  final sheet = snapshot.data;
                  if (sheet == null) return const Center(child: CircularProgressIndicator());
                  if (!sheet.form.fillable) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'This PDF has no form fields to fill in. Replace it with a '
                          'form-fillable sheet, or fill it in another app and upload it again.',
                          textAlign: TextAlign.center,
                          style: text.bodyMedium?.copyWith(color: GrimoireColors.textDim),
                        ),
                      ),
                    );
                  }
                  return LayoutBuilder(
                    builder: (context, box) {
                      final width = math.min(_maxPageWidth, box.maxWidth - 32);
                      final ratio = MediaQuery.devicePixelRatioOf(context);
                      _pixelWidth ??= math.min(2048, (width * ratio).round());
                      return ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: sheet.form.pages.length,
                        itemBuilder: (context, i) => Center(child: _pageView(sheet.form, i, width)),
                      );
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    child: _error == null
                        ? Text(
                            'Saving uploads a filled copy in place of this sheet.',
                            style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                          )
                        : Text(
                            _error!,
                            style: text.bodySmall?.copyWith(color: GrimoireColors.danger),
                          ),
                  ),
                  TextButton(onPressed: _saving ? null : _close, child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('sheet-save'),
                    onPressed: _saving || _sheet == null || !_sheet!.form.fillable ? null : _save,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageView(SheetForm form, int index, double width) {
    final size = form.pages[index];
    final scale = width / size.width;
    final fields = [
      for (var i = 0; i < form.fields.length; i++)
        if (form.fields[i].page == index) i,
    ];
    return Container(
      key: Key('sheet-page-$index'),
      width: width,
      height: size.height * scale,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 2))],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: FutureBuilder<ui.Image>(
              future: _page(index),
              builder: (context, snapshot) => switch (snapshot) {
                AsyncSnapshot(:final data?) => RawImage(image: data, fit: BoxFit.fill),
                AsyncSnapshot(:final error?) => Center(
                  child: Text(
                    "Page ${index + 1} couldn't be drawn: $error",
                    style: const TextStyle(color: Colors.black54),
                  ),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ),
          for (final i in fields) _fieldView(form, i, scale),
        ],
      ),
    );
  }

  /// The first widget of each field takes the typing; the field's other
  /// widgets (a name repeated on every page) show what it holds.
  bool _isFirst(SheetForm form, int i) =>
      form.fields.indexWhere((f) => f.name == form.fields[i].name) == i;

  Widget _fieldView(SheetForm form, int i, double scale) {
    final f = form.fields[i];
    final r = f.rect;
    final height = r.height * scale;
    final fontSize = f.multiline
        ? math.min(11 * scale, math.max(7.0, height * 0.6))
        : (height * 0.62).clamp(7.0, 16 * scale);
    const ink = Color(0xff111111);
    const tint = Color(0x223b82f6);
    final style = TextStyle(color: ink, fontSize: fontSize, height: 1.15);
    Widget child;
    switch (f.kind) {
      case SheetFieldKind.text:
        final controller = _text[f.name]!;
        if (f.readOnly || !_isFirst(form, i)) {
          child = ListenableBuilder(
            listenable: controller,
            builder: (_, _) => Text(
              controller.text,
              style: style,
              maxLines: f.multiline ? null : 1,
              overflow: TextOverflow.clip,
            ),
          );
        } else {
          child = TextField(
            key: Key('field-$i'),
            controller: controller,
            style: style,
            cursorColor: ink,
            maxLines: f.multiline ? null : 1,
            expands: f.multiline,
            textAlignVertical: f.multiline ? TextAlignVertical.top : TextAlignVertical.center,
            decoration: const InputDecoration.collapsed(hintText: null).copyWith(
              filled: true,
              fillColor: tint,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
            ),
          );
        }
      case SheetFieldKind.checkbox:
        final on = _values[f.name] == true;
        child = _Tap(
          key: Key('field-$i'),
          enabled: !f.readOnly,
          onTap: () => setState(() => _values[f.name] = !on),
          child: on ? Icon(Icons.check, color: ink, size: height * 0.9) : null,
        );
      case SheetFieldKind.radio:
        final on = _values[f.name] == f.exportValue && f.exportValue.isNotEmpty;
        child = _Tap(
          key: Key('field-$i'),
          enabled: !f.readOnly,
          round: true,
          onTap: () => setState(() => _values[f.name] = f.exportValue),
          child: on ? Icon(Icons.circle, color: ink, size: height * 0.55) : null,
        );
      case SheetFieldKind.choice:
        final value = '${_values[f.name] ?? ''}';
        final shown = Container(
          color: tint,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(value, style: style, maxLines: 1, overflow: TextOverflow.clip),
              ),
              if (!f.readOnly) Icon(Icons.arrow_drop_down, color: ink, size: height * 0.8),
            ],
          ),
        );
        child = f.readOnly || !_isFirst(form, i)
            ? shown
            : PopupMenuButton<String>(
                key: Key('field-$i'),
                tooltip: f.name,
                onSelected: (v) => setState(() => _values[f.name] = v),
                itemBuilder: (_) => [
                  for (final o in f.options) PopupMenuItem(value: o, child: Text(o)),
                ],
                child: shown,
              );
    }
    return Positioned(
      left: r.left * scale,
      top: r.top * scale,
      width: r.width * scale,
      height: height,
      child: Tooltip(
        message: f.name,
        waitDuration: const Duration(milliseconds: 800),
        child: child,
      ),
    );
  }
}

/// A check box or radio button drawn over the page.
class _Tap extends StatelessWidget {
  const _Tap({
    super.key,
    required this.onTap,
    required this.enabled,
    this.child,
    this.round = false,
  });

  final VoidCallback onTap;
  final bool enabled;
  final bool round;
  final Widget? child;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
    child: GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0x223b82f6),
          shape: round ? BoxShape.circle : BoxShape.rectangle,
        ),
        alignment: Alignment.center,
        child: child,
      ),
    ),
  );
}
