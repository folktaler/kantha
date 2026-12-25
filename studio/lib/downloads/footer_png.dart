import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';
import '../solver/geometry.dart';
import '../theme.dart' show kFallbackFonts, kPhoneFont;

/* The sheet's footer line (Geist 10 pt, softer ink), drawn by Flutter at
   300 px to the inch on a clear ground, as a PNG the PDF places at that size — so a
   Malayalam name is shaped by Flutter's text, not by the PDF. */
const footerPpi = 300.0;

/* The line is 10 pt and never wider than the grid above it (20 cm): a name too long for that is cut short with
   an ellipsis, and the words after it never are. */
final double footerMaxWidth = a4.bw / 2.54 * footerPpi;
const double footerSize = 10 * footerPpi / 72;
const _ink2 = Color(0xFF584F4B); // kantha.app's softer ink, 8:1 on white

/* Geist, then the studio's fallbacks, then Public Sans for the letters Geist cannot draw, such as ʻ and Ȁ: on the web only
   the faces named here draw a letter. take_menus.dart loads it before the footer is drawn. */
const _fallbacks = [...kFallbackFonts, 'Public Sans'];

/* The picture's top is the grid's foot. Its baseline is 3.5 mm under that, so the letters clear the grid and
   their tails end 4 mm or more from the paper's edge, inside what home printers can print; the rest of its height is
   for a script with deeper letters, such as Malayalam. Letters taller than that move the baseline down, and deeper ones
   move it up. Only a name too tall and deep for the picture is set smaller, as much as it needs to fit; the words after
   it stay 10 pt. The rows from _top to before _foot are where ink may be. */
const double _baseline = 3.5 / 25.4 * footerPpi;
final int _height = (5.2 / 25.4 * footerPpi).ceil(), _top = (0.3 / 25.4 * footerPpi).ceil() + 1, _foot = _height - 1;

TextPainter _line(String words, double size, double maxWidth, [List<String> more = const []]) => TextPainter(
      text: TextSpan(text: words, style: TextStyle(fontFamily: kPhoneFont, fontFamilyFallback: [..._fallbacks, ...more],
          fontSize: size, color: _ink2)),
      textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…', textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);

Future<ui.Image> _draw(int width, int height, void Function(Canvas) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

double _ascent(TextPainter p) => p.computeDistanceToActualBaseline(TextBaseline.alphabetic);

/* How far a line's ink reaches from where it starts on its baseline: up, down, left and right. Read from the line drawn
   with room all round it, as a letter's ink can pass the height and width its font states (Geist's own Ế does). */
Future<({int up, int down, int left, int right})> _inkOf(TextPainter p) async {
  final pad = (2 * footerSize).ceil(), base = pad + _ascent(p).ceil();
  final width = p.width.ceil() + 2 * pad, height = p.height.ceil() + 2 * pad;
  final image = await _draw(width, height, (c) => p.paint(c, Offset(pad.toDouble(), base - _ascent(p))));
  try {
    final px = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    var up = 0, down = 0, left = 0, right = 0;
    for (var i = 3; i < px.lengthInBytes; i += 4) {
      if (px.getUint8(i) == 0) continue;
      final x = i ~/ 4 % width - pad, y = i ~/ 4 ~/ width - base;
      up = math.max(up, -y);
      down = math.max(down, y + 1);
      left = math.max(left, -x);
      right = math.max(right, x + 1);
    }
    return (up: up, down: down, left: left, right: right);
  } finally {
    image.dispose();
  }
}

/* `phoneFaces`: in a test, the faces a phone would draw the name's other scripts with. */
Future<Uint8List> footerPng(String name, String madeWith, {@visibleForTesting List<String> phoneFaces = const []}) async {
  final room = _foot - _top;
  final rest = _line(' · $madeWith', footerSize, footerMaxWidth), restInk = await _inkOf(rest);
  final restWidth = math.max(rest.width.ceil(), restInk.right);
  var size = footerSize, left = 0;
  while (true) {
    final first = _line(name, size, (footerMaxWidth.floor() - restWidth - left).toDouble(), phoneFaces), ink = await _inkOf(first);
    final up = math.max(ink.up, restInk.up), down = math.max(ink.down, restInk.down);
    if (up + down > room && size > 1) {
      // As much smaller as this name's own ink needs, beside the words after it; measured again at that size.
      first.dispose();
      size *= math.min(0.99, math.min(room / (ink.up + ink.down),
          math.min((room - restInk.down) / ink.up, (room - restInk.up) / ink.down)));
      continue;
    }
    // A letter that starts left of its place, such as j, has its columns too; a name cut to fit gives them up first.
    if (ink.left > left && first.width.ceil() + ink.left + restWidth > footerMaxWidth) {
      first.dispose();
      left = ink.left;
      continue;
    }
    final baseline = math.min(math.max(_baseline.round(), _top + up), _foot - down);
    final start = ink.left, next = start + first.width.ceil();
    final image = await _draw(next + restWidth, _height, (c) {
      first.paint(c, Offset(start.toDouble(), baseline - _ascent(first)));
      rest.paint(c, Offset(next.toDouble(), baseline - _ascent(rest)));
    });
    first.dispose();
    rest.dispose();
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}
