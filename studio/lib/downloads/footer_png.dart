import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import '../solver/geometry.dart';
import '../theme.dart' show kFallbackFonts, kPhoneFont;

/* The sheet's footer line (Geist 10 pt, softer ink), drawn by Flutter at
   300 px to the inch on a clear ground, as a PNG the PDF places at that size — so a
   Malayalam name is shaped by Flutter's text, not by the PDF. */
const footerPpi = 300.0;

/* The line is always 10 pt and never wider than the grid above it (20 cm): a name too long for that is cut short with
   an ellipsis, and the words after it never are. */
final double footerMaxWidth = a4.bw / 2.54 * footerPpi;
const double footerSize = 10 * footerPpi / 72;
const _ink2 = Color(0xFF584F4B); // kantha.app's softer ink, 8:1 on white

/* The picture's top is the grid's foot. Its baseline is a fixed 3.5 mm under that, so the letters clear the grid and
   their tails end 4 mm or more from the paper's edge, inside what home printers can print; the rest of its height is
   for a script with deeper letters, such as Malayalam. */
const double _baseline = 3.5 / 25.4 * footerPpi, _height = 5.2 / 25.4 * footerPpi;

Future<Uint8List> footerPng(String name, String madeWith) async {
  TextPainter line(String words, double maxWidth) => TextPainter(
        text: TextSpan(text: words, style: const TextStyle(fontFamily: kPhoneFont, fontFamilyFallback: kFallbackFonts,
            fontSize: footerSize, color: _ink2)),
        textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…', textWidthBasis: TextWidthBasis.longestLine,
      )..layout(maxWidth: maxWidth);
  final rest = line(' · $madeWith', footerMaxWidth);
  final first = line(name, footerMaxWidth.floor() - rest.width.ceilToDouble());
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  var x = 0.0;
  for (final p in [first, rest]) {
    p.paint(canvas, Offset(x, _baseline.roundToDouble() - p.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
    x += p.width.ceilToDouble();
    p.dispose();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(x.toInt(), _height.ceil());
  picture.dispose();
  try {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
