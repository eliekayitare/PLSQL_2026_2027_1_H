"""Typesets docs/proposal.md (the proposal text) as a one-page PDF."""

import re
import sys
from pathlib import Path

from reportlab.lib.enums import TA_JUSTIFY
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.platypus import ListFlowable, ListItem, Paragraph, SimpleDocTemplate

src, out = Path(sys.argv[1]), Path(sys.argv[2])
base = ParagraphStyle("b", fontName="Helvetica", fontSize=9.4, leading=12, alignment=TA_JUSTIFY, spaceAfter=3)
h1 = ParagraphStyle("h1", fontName="Helvetica-Bold", fontSize=14, leading=17, spaceAfter=2)
sub = ParagraphStyle("s", fontName="Helvetica", fontSize=9, leading=11, textColor="#555555", spaceAfter=6)
h2 = ParagraphStyle("h2", fontName="Helvetica-Bold", fontSize=10.5, leading=13, spaceBefore=5, spaceAfter=2)


def inline(t: str) -> str:
    t = t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)


story, items = [], []


def flush():
    global items
    if items:
        story.append(
            ListFlowable(
                [ListItem(Paragraph(inline(i), base), leftIndent=10) for i in items],
                bulletType="bullet",
                start="•",
                leftIndent=10,
                bulletFontSize=8,
            )
        )
        items = []


for line in src.read_text().splitlines():
    s = line.strip()
    if not s:
        flush()
        continue
    if s.startswith("# "):
        story.append(Paragraph(inline(s[2:]), h1))
    elif s.startswith("_") and s.endswith("_"):
        story.append(Paragraph(inline(s.strip("_")), sub))
    elif s.startswith("## "):
        flush()
        story.append(Paragraph(inline(s[3:]), h2))
    elif s.startswith("- "):
        items.append(s[2:])
    else:
        flush()
        story.append(Paragraph(inline(s), base))
flush()
doc = SimpleDocTemplate(
    str(out),
    pagesize=A4,
    leftMargin=16 * mm,
    rightMargin=16 * mm,
    topMargin=13 * mm,
    bottomMargin=12 * mm,
    title="Umuganda QR attendance - proposal",
)
pages = []
doc.build(story, onLaterPages=lambda c, d: pages.append(d.page))
print(f"{out}: {1 + len(pages)} page(s)")
