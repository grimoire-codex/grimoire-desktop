"""Builds test/fixtures/sheet_form.pdf: a two-page form-fillable character
sheet covering each field kind the in-app sheet editor handles, written by
another PDF library (PyMuPDF) rather than the one the app fills it with.

    python3 test/fixtures/make_sheet_form.py test/fixtures/sheet_form.pdf

Needs PyMuPDF (`pip install pymupdf`; Grimoire's backend already has it)."""
import sys
import fitz

out = sys.argv[1]
doc = fitz.open()
p1 = doc.new_page(width=612, height=792)
p1.insert_text((72, 60), "Character Sheet", fontsize=20)

def add(page, kind, name, rect, value=None, **kw):
    w = fitz.Widget()
    w.field_type = kind
    w.field_name = name
    w.rect = fitz.Rect(*rect)
    for k, v in kw.items():
        setattr(w, k, v)
    if value is not None:
        w.field_value = value
    page.add_widget(w)
    return w

p1.insert_text((72, 95), "Name", fontsize=10)
add(p1, fitz.PDF_WIDGET_TYPE_TEXT, "Name", (120, 82, 400, 100), "Ash")
p1.insert_text((72, 135), "Notes", fontsize=10)
add(p1, fitz.PDF_WIDGET_TYPE_TEXT, "Notes", (120, 120, 400, 180), "",
    field_flags=fitz.PDF_TX_FIELD_IS_MULTILINE)
p1.insert_text((72, 205), "Inspired", fontsize=10)
add(p1, fitz.PDF_WIDGET_TYPE_CHECKBOX, "Inspired", (130, 195, 144, 209), False)
p1.insert_text((72, 235), "Class", fontsize=10)
add(p1, fitz.PDF_WIDGET_TYPE_COMBOBOX, "Class", (120, 222, 300, 240), "Fighter",
    choice_values=["Fighter", "Wizard", "Rogue"])
p1.insert_text((72, 265), "Alignment", fontsize=10)
add(p1, fitz.PDF_WIDGET_TYPE_RADIOBUTTON, "Alignment", (130, 255, 144, 269), True)
p1.insert_text((150, 265), "Good", fontsize=10)
add(p1, fitz.PDF_WIDGET_TYPE_RADIOBUTTON, "Alignment", (200, 255, 214, 269), False)
p1.insert_text((220, 265), "Evil", fontsize=10)
p1.insert_text((72, 295), "Level", fontsize=10)
add(p1, fitz.PDF_WIDGET_TYPE_TEXT, "Level", (120, 282, 200, 300), "3",
    field_flags=fitz.PDF_FIELD_IS_READ_ONLY)

p2 = doc.new_page(width=612, height=792)
p2.insert_text((72, 60), "Page two", fontsize=20)
p2.insert_text((72, 95), "Name", fontsize=10)
add(p2, fitz.PDF_WIDGET_TYPE_TEXT, "Name", (120, 82, 400, 100), "Ash")
p2.insert_text((72, 125), "Ring", fontsize=10)
add(p2, fitz.PDF_WIDGET_TYPE_CHECKBOX, "Ring", (130, 115, 144, 129), True)
doc.save(out)
print("fields:", [(w.field_name, w.field_type_string, w.field_value) for pg in doc for w in pg.widgets()])

# PyMuPDF names radio on-states True/False; give them real export values.
doc = fitz.open(out)
for xref in range(1, doc.xref_length()):
    obj = doc.xref_object(xref, compressed=True)
    if "/T(Alignment)" in obj:
        doc.update_object(xref, obj.replace("/V/True", "/V/Good"))
    elif "/Parent" in obj and "/True " in obj and "/Off" in obj and "/AS/True" in obj:
        doc.update_object(xref, obj.replace("/True ", "/Good ").replace("/AS/True", "/AS/Good"))
    elif "/Parent" in obj and "/False " in obj:
        doc.update_object(xref, obj.replace("/False ", "/Evil "))
doc.save(out + ".tmp", garbage=1)
doc.close()
import os
os.replace(out + ".tmp", out)
