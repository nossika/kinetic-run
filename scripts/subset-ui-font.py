#!/usr/bin/env python3
"""Rebuild the bundled UI subset; requires fonttools only for font maintenance."""
import argparse
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('font', type=Path, help='Original NotoSansSC-Regular.ttf (OFL)')
args = parser.parse_args()
root = Path(__file__).resolve().parent.parent
text = ''.join(p.read_text() for p in (root / 'src').rglob('*.gd'))
text += ''.join(chr(i) for i in range(32, 127))
font = TTFont(args.font)
subsetter = subset.Subsetter()
subsetter.populate(text=text)
subsetter.subset(font)
font.save(root / 'assets/fonts/noto_sans_sc_ui.ttf')
