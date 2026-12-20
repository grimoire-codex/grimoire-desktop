import 'dart:ffi';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;
import 'package:pdfrx/pdfrx.dart';

/// The kinds of form field a sheet can hold that the editor fills in.
enum SheetFieldKind { text, checkbox, radio, choice }

/// One widget of a form field on a page: where it sits and what it holds.
///
/// A field shown in several places (a name repeated on every page) has one
/// widget per place, all sharing [name] and one value.
class SheetField {
  const SheetField({
    required this.name,
    required this.kind,
    required this.page,
    required this.rect,
    this.value = '',
    this.checked = false,
    this.exportValue = '',
    this.options = const [],
    this.readOnly = false,
    this.multiline = false,
  });

  final String name;
  final SheetFieldKind kind;

  /// The page it is on, from 0.
  final int page;

  /// Where on the page, in points from the page's top-left corner.
  final ui.Rect rect;

  /// A text or choice field's value.
  final String value;

  /// Whether a check box or radio button is on.
  final bool checked;

  /// What a check box or radio button stands for when on (its "on" state).
  final String exportValue;

  /// A choice field's options, as shown.
  final List<String> options;
  final bool readOnly;
  final bool multiline;
}

/// What a sheet's form holds: its pages' sizes in points and its fields.
class SheetForm {
  const SheetForm({required this.pages, required this.fields});

  final List<ui.Size> pages;
  final List<SheetField> fields;

  bool get fillable => fields.any((f) => !f.readOnly);

  /// Each field's value as the editor keeps it: text for text and choice
  /// fields, on or off for a check box, the chosen button's export value (or
  /// empty) for a radio group.
  Map<String, Object> values() {
    final out = <String, Object>{};
    for (final f in fields) {
      switch (f.kind) {
        case SheetFieldKind.text || SheetFieldKind.choice:
          out.putIfAbsent(f.name, () => f.value);
        case SheetFieldKind.checkbox:
          out[f.name] = (out[f.name] as bool? ?? false) || f.checked;
        case SheetFieldKind.radio:
          final current = out[f.name] as String? ?? '';
          out[f.name] = f.checked ? f.exportValue : current;
      }
    }
    return out;
  }
}

/// The fields whose value in [edited] differs from [original].
Map<String, Object> changedValues(Map<String, Object> original, Map<String, Object> edited) => {
  for (final MapEntry(:key, :value) in edited.entries)
    if (original[key] != value) key: value,
};

/// Reads, renders and fills form-fillable PDF sheets.
abstract interface class SheetFormEngine {
  Future<SheetForm> read(Uint8List pdf);

  /// Page [page] (from 0) drawn [pixelWidth] pixels wide, without its form
  /// fields' own drawing: the editor lays its fields over the page.
  Future<ui.Image> renderPage(Uint8List pdf, int page, {required int pixelWidth});

  /// A copy of [pdf] with [values] (as [SheetForm.values] keeps them, by field
  /// name) written into its form.
  Future<Uint8List> fill(Uint8List pdf, Map<String, Object> values);
}

/// How screens fill sheets. Tests swap in a fake.
final sheetFormEngineProvider = Provider<SheetFormEngine>((ref) => PdfiumSheetFormEngine());

/// [SheetFormEngine] on PDFium, the same library pdfrx draws pages with. The
/// form work runs on pdfrx's PDFium worker, so it never blocks the window and
/// never races pdfrx's own use of PDFium.
class PdfiumSheetFormEngine implements SheetFormEngine {
  Future<void> _ready() => pdfrxFlutterInitialize();

  @override
  Future<SheetForm> read(Uint8List pdf) async {
    await _ready();
    final raw = await PdfrxEntryFunctions.instance.compute(_readForm, (
      pdf: pdf,
      module: Pdfrx.pdfiumModulePath,
    ));
    return SheetForm(
      pages: [for (final p in raw.pages) ui.Size(p.$1, p.$2)],
      fields: [
        for (final f in raw.fields)
          SheetField(
            name: f.name,
            kind: f.kind,
            page: f.page,
            rect: ui.Rect.fromLTRB(f.rect.$1, f.rect.$2, f.rect.$3, f.rect.$4),
            value: f.value,
            checked: f.checked,
            exportValue: f.exportValue,
            options: f.options,
            readOnly: f.readOnly,
            multiline: f.multiline,
          ),
      ],
    );
  }

  @override
  Future<ui.Image> renderPage(Uint8List pdf, int page, {required int pixelWidth}) async {
    await _ready();
    final doc = await PdfDocument.openData(pdf);
    try {
      final p = doc.pages[page];
      final height = (pixelWidth * p.height / p.width).round();
      final image = await p.render(
        fullWidth: pixelWidth.toDouble(),
        fullHeight: height.toDouble(),
        backgroundColor: 0xffffffff,
        annotationRenderingMode: PdfAnnotationRenderingMode.none,
      );
      if (image == null) throw StateError('Page ${page + 1} could not be drawn');
      try {
        return await image.createImage();
      } finally {
        image.dispose();
      }
    } finally {
      await doc.dispose();
    }
  }

  @override
  Future<Uint8List> fill(Uint8List pdf, Map<String, Object> values) async {
    await _ready();
    return PdfrxEntryFunctions.instance.compute(_fillForm, (
      pdf: pdf,
      module: Pdfrx.pdfiumModulePath,
      values: values,
    ));
  }
}

// --------------------------------------------------------------- on the worker
//
// Everything below runs on pdfrx's PDFium worker isolate, so it passes plain
// records in and out.

typedef _RawField = ({
  String name,
  SheetFieldKind kind,
  int page,
  (double, double, double, double) rect,
  String value,
  bool checked,
  String exportValue,
  List<String> options,
  bool readOnly,
  bool multiline,
});

typedef _RawForm = ({List<(double, double)> pages, List<_RawField> fields});

/// An open document with its form, closed by [close].
class _Form {
  _Form(this.lib, Uint8List pdf) {
    data = malloc<Uint8>(pdf.length);
    data.asTypedList(pdf.length).setAll(0, pdf);
    doc = lib.FPDF_LoadMemDocument64(data.cast(), pdf.length, nullptr);
    if (doc == nullptr) {
      malloc.free(data);
      throw StateError("This PDF can't be opened (PDFium error ${lib.FPDF_GetLastError()})");
    }
    info = calloc<pdfium.FPDF_FORMFILLINFO>();
    info.ref.version = 1;
    form = lib.FPDFDOC_InitFormFillEnvironment(doc, info);
  }

  final pdfium.PDFium lib;
  late final Pointer<Uint8> data;
  late final pdfium.FPDF_DOCUMENT doc;
  late final Pointer<pdfium.FPDF_FORMFILLINFO> info;
  late final pdfium.FPDF_FORMHANDLE form;

  int get pageCount => lib.FPDF_GetPageCount(doc);

  /// Runs [body] with page [index] loaded for form work.
  T onPage<T>(int index, T Function(pdfium.FPDF_PAGE page) body) {
    final page = lib.FPDF_LoadPage(doc, index);
    if (page == nullptr) throw StateError('Page ${index + 1} could not be loaded');
    lib.FORM_OnAfterLoadPage(page, form);
    try {
      return body(page);
    } finally {
      lib.FORM_OnBeforeClosePage(page, form);
      lib.FPDF_ClosePage(page);
    }
  }

  /// The page's form widgets, each closed after [body] sees it.
  void eachWidget(pdfium.FPDF_PAGE page, void Function(pdfium.FPDF_ANNOTATION annot) body) {
    final count = lib.FPDFPage_GetAnnotCount(page);
    for (var i = 0; i < count; i++) {
      final annot = lib.FPDFPage_GetAnnot(page, i);
      if (annot == nullptr) continue;
      try {
        if (lib.FPDFAnnot_GetSubtype(annot) == pdfium.FPDF_ANNOT_WIDGET) body(annot);
      } finally {
        lib.FPDFPage_CloseAnnot(annot);
      }
    }
  }

  SheetFieldKind? kindOf(pdfium.FPDF_ANNOTATION annot) =>
      switch (lib.FPDFAnnot_GetFormFieldType(form, annot)) {
        pdfium.FPDF_FORMFIELD_TEXTFIELD => SheetFieldKind.text,
        pdfium.FPDF_FORMFIELD_CHECKBOX => SheetFieldKind.checkbox,
        pdfium.FPDF_FORMFIELD_RADIOBUTTON => SheetFieldKind.radio,
        pdfium.FPDF_FORMFIELD_COMBOBOX || pdfium.FPDF_FORMFIELD_LISTBOX => SheetFieldKind.choice,
        _ => null, // push buttons, signatures, XFA
      };

  String name(pdfium.FPDF_ANNOTATION a) =>
      _wide((buf, len) => lib.FPDFAnnot_GetFormFieldName(form, a, buf, len));

  String value(pdfium.FPDF_ANNOTATION a) =>
      _wide((buf, len) => lib.FPDFAnnot_GetFormFieldValue(form, a, buf, len));

  String exportValue(pdfium.FPDF_ANNOTATION a) =>
      _wide((buf, len) => lib.FPDFAnnot_GetFormFieldExportValue(form, a, buf, len));

  bool checked(pdfium.FPDF_ANNOTATION a) => lib.FPDFAnnot_IsChecked(form, a) != 0;

  List<String> options(pdfium.FPDF_ANNOTATION a) => [
    for (var i = 0; i < lib.FPDFAnnot_GetOptionCount(form, a); i++)
      _wide((buf, len) => lib.FPDFAnnot_GetOptionLabel(form, a, i, buf, len)),
  ];

  /// The widget's rectangle in PDF page space: left, bottom, right, top.
  (double, double, double, double) pageRect(pdfium.FPDF_ANNOTATION a) {
    final r = calloc<pdfium.FS_RECTF>();
    try {
      lib.FPDFAnnot_GetRect(a, r);
      final left = r.ref.left < r.ref.right ? r.ref.left : r.ref.right;
      final right = r.ref.left < r.ref.right ? r.ref.right : r.ref.left;
      final bottom = r.ref.bottom < r.ref.top ? r.ref.bottom : r.ref.top;
      final top = r.ref.bottom < r.ref.top ? r.ref.top : r.ref.bottom;
      return (left, bottom, right, top);
    } finally {
      calloc.free(r);
    }
  }

  /// [rect] (page space) as left, top, right, bottom points from the drawn
  /// page's top-left, the way pdfrx draws it (crop box and rotation applied).
  (double, double, double, double) toDisplay(
    pdfium.FPDF_PAGE page,
    (double, double, double, double) rect,
  ) {
    // PDFium maps to whole device pixels; a large device keeps the precision.
    const scale = 64;
    final w = lib.FPDF_GetPageWidthF(page);
    final h = lib.FPDF_GetPageHeightF(page);
    final x = calloc<Int>();
    final y = calloc<Int>();
    try {
      (double, double) map(double px, double py) {
        lib.FPDF_PageToDevice(
          page,
          0,
          0,
          (w * scale).round(),
          (h * scale).round(),
          0,
          px,
          py,
          x,
          y,
        );
        return (x.value / scale, y.value / scale);
      }

      final a = map(rect.$1, rect.$2);
      final b = map(rect.$3, rect.$4);
      return (
        a.$1 < b.$1 ? a.$1 : b.$1,
        a.$2 < b.$2 ? a.$2 : b.$2,
        a.$1 < b.$1 ? b.$1 : a.$1,
        a.$2 < b.$2 ? b.$2 : a.$2,
      );
    } finally {
      calloc
        ..free(x)
        ..free(y);
    }
  }

  /// Text from a PDFium call that fills a UTF-16LE buffer and answers the
  /// bytes it needs, terminator included.
  String _wide(int Function(Pointer<UnsignedShort> buffer, int length) call) {
    final needed = call(nullptr, 0);
    if (needed <= 2) return '';
    final buf = calloc<Uint8>(needed);
    try {
      call(buf.cast(), needed);
      final units = buf.cast<Uint16>().asTypedList(needed ~/ 2 - 1);
      return String.fromCharCodes(units);
    } finally {
      calloc.free(buf);
    }
  }

  void close() {
    lib.FPDFDOC_ExitFormFillEnvironment(form);
    calloc.free(info);
    lib.FPDF_CloseDocument(doc);
    malloc.free(data);
  }
}

pdfium.PDFium _library(String? module) => pdfium.getPdfium(modulePath: module);

_RawForm _readForm(({Uint8List pdf, String? module}) message) {
  final f = _Form(_library(message.module), message.pdf);
  try {
    final pages = <(double, double)>[];
    final fields = <_RawField>[];
    for (var i = 0; i < f.pageCount; i++) {
      f.onPage(i, (page) {
        pages.add((f.lib.FPDF_GetPageWidthF(page), f.lib.FPDF_GetPageHeightF(page)));
        f.eachWidget(page, (annot) {
          final kind = f.kindOf(annot);
          final flags = f.lib.FPDFAnnot_GetFlags(annot);
          if (kind == null ||
              flags & (pdfium.FPDF_ANNOT_FLAG_HIDDEN | pdfium.FPDF_ANNOT_FLAG_NOVIEW) != 0) {
            return;
          }
          final fieldFlags = f.lib.FPDFAnnot_GetFormFieldFlags(f.form, annot);
          final button = kind == SheetFieldKind.checkbox || kind == SheetFieldKind.radio;
          fields.add((
            name: f.name(annot),
            kind: kind,
            page: i,
            rect: f.toDisplay(page, f.pageRect(annot)),
            // PDFium keeps line breaks as CR LF; the editor uses LF.
            value: button ? '' : f.value(annot).replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
            checked: button && f.checked(annot),
            exportValue: button ? f.exportValue(annot) : '',
            options: kind == SheetFieldKind.choice ? f.options(annot) : const [],
            readOnly: fieldFlags & pdfium.FPDF_FORMFLAG_READONLY != 0,
            multiline:
                kind == SheetFieldKind.text &&
                fieldFlags & pdfium.FPDF_FORMFLAG_TEXT_MULTILINE != 0,
          ));
        });
      });
    }
    return (pages: pages, fields: fields);
  } finally {
    f.close();
  }
}

Uint8List _fillForm(({Uint8List pdf, String? module, Map<String, Object> values}) message) {
  final f = _Form(_library(message.module), message.pdf);
  try {
    // A field shown in several places is one field: written once.
    final done = <String>{};
    for (var i = 0; i < f.pageCount; i++) {
      f.onPage(i, (page) {
        f.eachWidget(page, (annot) {
          final kind = f.kindOf(annot);
          if (kind == null) return;
          final name = f.name(annot);
          final wanted = message.values[name];
          if (wanted == null || done.contains(name)) return;
          if (f.lib.FPDFAnnot_GetFormFieldFlags(f.form, annot) & pdfium.FPDF_FORMFLAG_READONLY !=
              0) {
            return;
          }
          switch (kind) {
            case SheetFieldKind.text:
              _type(f, page, annot, '$wanted');
              done.add(name);
            case SheetFieldKind.choice:
              final index = f.options(annot).indexOf('$wanted');
              if (f.lib.FORM_SetFocusedAnnot(f.form, annot) != 0) {
                if (index >= 0) {
                  f.lib.FORM_SetIndexSelected(f.form, page, index, 1);
                } else {
                  // An editable combo box takes text that is not an option.
                  f.lib.FORM_SelectAllText(f.form, page);
                  _replace(f, page, '$wanted');
                }
                f.lib.FORM_ForceToKillFocus(f.form);
              }
              done.add(name);
            case SheetFieldKind.checkbox:
              if (f.checked(annot) != (wanted == true)) _click(f, page, annot);
              done.add(name);
            case SheetFieldKind.radio:
              // The group is done once the wanted button is on; a group can't
              // be turned all off, as in any PDF viewer.
              if ('$wanted'.isNotEmpty && f.exportValue(annot) == wanted) {
                if (!f.checked(annot)) _click(f, page, annot);
                done.add(name);
              }
          }
        });
      });
    }
    return _save(f);
  } finally {
    f.close();
  }
}

/// Puts [text] in a text field the way typing would, so PDFium redraws it.
void _type(_Form f, pdfium.FPDF_PAGE page, pdfium.FPDF_ANNOTATION annot, String text) {
  if (f.lib.FORM_SetFocusedAnnot(f.form, annot) == 0) return;
  f.lib.FORM_SelectAllText(f.form, page);
  _replace(f, page, text);
  f.lib.FORM_ForceToKillFocus(f.form);
}

void _replace(_Form f, pdfium.FPDF_PAGE page, String text) {
  final units = text.codeUnits;
  final buf = calloc<Uint16>(units.length + 1);
  try {
    buf.asTypedList(units.length + 1)
      ..setAll(0, units)
      ..[units.length] = 0;
    f.lib.FORM_ReplaceSelection(f.form, page, buf.cast());
  } finally {
    calloc.free(buf);
  }
}

/// Clicks a check box or radio button in its middle.
void _click(_Form f, pdfium.FPDF_PAGE page, pdfium.FPDF_ANNOTATION annot) {
  final r = f.pageRect(annot);
  final x = (r.$1 + r.$3) / 2;
  final y = (r.$2 + r.$4) / 2;
  f.lib.FORM_OnMouseMove(f.form, page, 0, x, y);
  f.lib.FORM_OnLButtonDown(f.form, page, 0, x, y);
  f.lib.FORM_OnLButtonUp(f.form, page, 0, x, y);
  f.lib.FORM_ForceToKillFocus(f.form);
}

typedef _WriteBlock =
    NativeCallable<Int Function(Pointer<pdfium.FPDF_FILEWRITE>, Pointer<Void>, UnsignedLong)>;

Uint8List _save(_Form f) {
  final out = BytesBuilder(copy: false);
  int write(Pointer<pdfium.FPDF_FILEWRITE> self, Pointer<Void> data, int size) {
    out.add(Uint8List.fromList(data.cast<Uint8>().asTypedList(size)));
    return 1;
  }

  final callback = _WriteBlock.isolateLocal(write, exceptionalReturn: 0);
  final fw = calloc<pdfium.FPDF_FILEWRITE>();
  try {
    fw.ref.version = 1;
    fw.ref.WriteBlock = callback.nativeFunction;
    // A whole new file rather than an update appended to the old one.
    const noIncremental = 2;
    if (f.lib.FPDF_SaveAsCopy(f.doc, fw, noIncremental) == 0) {
      throw StateError('The filled sheet could not be saved');
    }
    return out.takeBytes();
  } finally {
    calloc.free(fw);
    callback.close();
  }
}
