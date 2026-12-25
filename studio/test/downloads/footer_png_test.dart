import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kantha_studio/downloads/footer_png.dart';
import 'package:kantha_studio/l10n/app_localizations.dart';
import 'package:kantha_studio/platform/fonts.dart' show loadMalayalam;
import '../support/fonts.dart';

/* The inked box of a picture: its first and last inked column and row. */
({int left, int right, int top, int bottom}) ink(img.Image p) {
  var l = p.width, r = -1, t = p.height, b = -1;
  for (final x in p) {
    if (x.a < 40) continue;
    if (x.x < l) l = x.x;
    if (x.x > r) r = x.x;
    if (x.y < t) t = x.y;
    if (x.y > b) b = x.y;
  }
  return (left: l, right: r, top: t, bottom: b);
}

double mm(num px) => px / footerPpi * 25.4;

void main() {
  setUp(() async => Future.wait([loadFonts(), loadMalayalam()]));

  Future<img.Image> footer(WidgetTester tester, String name, String line, [List<String> phoneFaces = const []]) async =>
      img.decodePng((await tester.runAsync(() => footerPng(name, line, phoneFaces: phoneFaces)))!)!;

  /* The last pixels of the line, as wide as the words after the name are on their own but for the space they start with,
     which a letter before it may lean into. */
  Uint8List tail(img.Image p, int width) =>
      img.copyCrop(p, x: p.width - width + 6, y: 0, width: width - 6, height: p.height).getBytes();

  /* The words after the name, cut to their ink, wherever their baseline is. */
  Uint8List words(img.Image p, img.Image alone) {
    final from = ink(alone).left, width = alone.width - from;
    final t = img.copyCrop(p, x: p.width - width, y: 0, width: width, height: p.height), box = ink(t);
    return img.copyCrop(t, x: box.left, y: box.top, width: box.right - box.left + 1, height: box.bottom - box.top + 1).getBytes();
  }

  test('the footer is 10 pt at 300 px to the inch', () => expect(footerSize * 72 / footerPpi, closeTo(10, 1e-9)));

  // The longest name the studio's Design name field takes is 80 characters; a copy adds " copy", and a file can hold more.
  final names = {
    'short': 'Zinnia', 'none': '', '80 of the widest letter': 'W' * 80, 'a sentence of 80': 'A birthday panel for my grandmother in Kochi, sewn from all of her old saris 123',
    '80 in Malayalam': ('കാന്ത ഒരു പരീക്ഷണം ' * 8).substring(0, 80), 'longer than the field takes': 'Zinnia copy' * 40,
  };

  testWidgets('in every language, however long the name, the line is no wider than the grid and the words after the name '
      'are whole, at the same size', (tester) async {
    for (final locale in L.supportedLocales) {
      final line = lookupL(locale).canvasMadeWith;
      final alone = await footer(tester, '', line);
      expect(alone.width, lessThan(footerMaxWidth / 2), reason: '$locale: room for a name');
      for (final MapEntry(key: what, value: name) in names.entries) {
        final p = await footer(tester, name, line);
        expect(p.width, lessThanOrEqualTo(footerMaxWidth), reason: '$locale, $what: its width');
        expect(tail(p, alone.width), tail(alone, alone.width), reason: '$locale, $what: the words after the name');
      }
    }
  });

  testWidgets('a name that fits is whole, and one that does not ends in an ellipsis', (tester) async {
    double wide(String s) => (TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: s,
        style: const TextStyle(fontFamily: 'Geist', fontSize: footerSize)))..layout()).width;
    final alone = await footer(tester, '', 'made with kantha.app');
    final fits = await footer(tester, names['a sentence of 80']!, 'made with kantha.app');
    expect(fits.width - alone.width, closeTo(wide(names['a sentence of 80']!), 1.5), reason: 'a name of 80 usual letters');
    final cut = await footer(tester, 'W' * 80, 'made with kantha.app');
    final kept = [for (var n = 1; n < 80; n++) n].lastWhere((n) => wide('${'W' * n}…') <= footerMaxWidth - alone.width);
    expect(cut.width - alone.width, closeTo(wide('${'W' * kept}…'), 4), reason: 'cut at the grid, no sooner');
  });

  testWidgets('its letters clear the grid above and stay in the part of the margin a printer reaches', (tester) async {
    for (final MapEntry(key: what, value: name) in names.entries) {
      final p = await footer(tester, name, 'made with kantha.app'), box = ink(p);
      // The picture's top is the grid's foot; the bottom margin is 8.5 mm.
      expect(mm(box.top), greaterThan(0.3), reason: '$what: clear of the grid');
      expect(box.bottom, lessThan(p.height - 1), reason: '$what: no tail cut off');
      expect(8.5 - mm(box.bottom + 1), greaterThan(what.contains('Malayalam') ? 3.4 : 4.2), reason: '$what: from the edge');
    }
  });

  /* Names with letters taller or deeper than English ones. The studio has no face for the last three: a phone draws them
     with its own, and here they are drawn with the Mac's, where it has them. */
  final tall = {
    'English': ('Zinnia', null), 'Vietnamese, two accents to a letter': ('ẾỖÅ Ẩm thực Ự', null),
    'Malayalam': ('കാന്ത ഒരു പരീക്ഷണം സ്ത്രീ', null), 'letters Geist makes from two, a letter and its dot': ('Paṭṭu ṛ ṣ ḍ ḥ ṅ ẓ', null),
    'very long': ('ẾPaṭṭu ' * 60, null),
    'Urdu': ('کڑھائی والی گڑیا ٹھیک', '/System/Library/Fonts/NotoNastaliq.ttc'),
    'Thai': ('ผ้าปะที่ปู่ให้ ญี่ปุ่น', '/System/Library/Fonts/Supplemental/Thonburi.ttc'),
    'Burmese': ('မြန်မာချုပ်လုပ်ငန်း ကြိုး', '/System/Library/Fonts/NotoSansMyanmar.ttc'),
  };
  for (final MapEntry(key: what, value: (name, face)) in tall.entries) {
    testWidgets('no letter is cut off or on the grid, and the words after the name stay 10 pt: $what', (tester) async {
      if (face != null) {
        await tester.runAsync(() => (FontLoader('Mac $what')
          ..addFont(Future.value(ByteData.sublistView(File(face).readAsBytesSync())))).load());
      }
      final alone = await footer(tester, '', 'made with kantha.app');
      final p = await footer(tester, name, 'made with kantha.app', ['Mac $what']);
      if (face != null) {
        expect(p.getBytes(), isNot((await footer(tester, name, 'made with kantha.app')).getBytes()), reason: 'its own letters, not boxes');
      }
      final inked = p.where((x) => x.a > 0).map((x) => x.y).toSet();
      expect(p.height, alone.height, reason: 'the same place under the grid');
      expect(inked.contains(0) || inked.contains(p.height - 1), isFalse, reason: 'ink on its first or last row');
      expect(mm(ink(p).top), greaterThan(0.3), reason: 'clear of the grid');
      expect(p.width, lessThanOrEqualTo(footerMaxWidth));
      expect(words(p, alone), words(alone, alone));
      final tenPt = (TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: name, style: TextStyle(fontFamily: 'Geist',
          fontFamilyFallback: ['Noto Sans Malayalam', 'Public Sans', 'Mac $what'], fontSize: footerSize)))..layout()).width;
      if (face == null) {
        if (what != 'very long') expect(p.width - alone.width, closeTo(tenPt, 4), reason: 'the name too is 10 pt');
      } else if (p.width - alone.width < tenPt - 4) {
        expect(ink(p).bottom - ink(p).top, greaterThan(p.height - 10), reason: 'set smaller only as much as it needs to fit');
      }
    }, skip: face != null && !File(face).existsSync());
  }

  testWidgets('a letter Geist has not is drawn in Public Sans, not as a box', (tester) async {
    final box = await footer(tester, '\u{10FFFD}', 'x'), okina = await footer(tester, 'ʻ', 'x');
    expect(okina.getBytes(), isNot(box.getBytes()));
  });

  testWidgets('a letter that starts left of its place is whole', (tester) async {
    final alone = await footer(tester, '', 'x'), p = await footer(tester, 'jasmine', 'x');
    final wide = (TextPainter(textDirection: TextDirection.ltr, text: const TextSpan(text: 'jasmine',
        style: TextStyle(fontFamily: 'Geist', fontSize: footerSize)))..layout()).width;
    expect(p.width - alone.width, greaterThan(wide.ceil()), reason: 'the columns its j reaches back over');
  });

  testWidgets('its words are the softer ink', (tester) async {
    final p = await footer(tester, 'Zinnia', 'made with kantha.app');
    final solid = p.where((x) => x.a == 255).map((x) => (x.r, x.g, x.b)).toSet();
    expect(solid, {(0x58, 0x4F, 0x4B)});
  });
}
