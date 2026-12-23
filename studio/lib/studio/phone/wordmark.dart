/* The KANTHA wordmark in the studio's top bar (owner, 23 December 2026), in place of the design's name. Its letters are
   the kit's cut letters, the same outlines as kit/mark/kantha-letters.json in the site's repository: each letter drawn
   on an 8 × 8 grid, a gap of 1 between letters, so the word is 53 units wide and 8 tall. Painted, not set in a font,
   so it is the same on every phone. A screen reader hears a header named Kantha; it is not a button. */
import 'package:flutter/widgets.dart';
import 'phone_theme.dart';

/* Each letter's outline, corner by corner, in grid units (kantha-letters.json, "letters"). */
const _letters = <String, List<(double, double)>>{
  'K': [(0, 0), (2, 0), (2, 1), (3, 0), (8, 0), (8, 3), (7, 4), (8, 5), (8, 8), (3, 8), (2, 7), (2, 8), (0, 8)],
  'A': [(1, 0), (7, 0), (8, 1), (8, 8), (5, 8), (4, 7), (3, 8), (0, 8), (0, 1)],
  'N': [(0, 0), (5, 0), (6, 1), (6, 0), (8, 0), (8, 8), (3, 8), (2, 7), (2, 8), (0, 8)],
  'T': [(0, 0), (8, 0), (8, 2), (6, 2), (8, 4), (8, 8), (0, 8), (0, 4), (2, 2), (0, 2)],
  'H': [(0, 0), (2, 0), (3, 1), (5, 1), (6, 0), (8, 0), (8, 8), (6, 8), (5, 7), (3, 7), (2, 8), (0, 8)],
};
const _word = 'KANTHA', _grid = 8.0, _gap = 1.0;
const _units = _word.length * _grid + (_word.length - 1) * _gap;

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, required this.width});
  final double width;

  /* Its height for a width: 8 units of 53. */
  static double heightFor(double width) => width * _grid / _units;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        label: 'Kantha',
        child: CustomPaint(size: Size(width, heightFor(width)), painter: const _WordmarkPainter()),
      );
}

class _WordmarkPainter extends CustomPainter {
  const _WordmarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / _units, path = Path();
    for (var i = 0; i < _word.length; i++) {
      final left = i * (_grid + _gap);
      path.addPolygon([for (final (x, y) in _letters[_word[i]]!) Offset((left + x) * unit, y * unit)], true);
    }
    canvas.drawPath(path, Paint()..color = PhonePalette.text);
  }

  @override
  bool shouldRepaint(_WordmarkPainter old) => false;
}
