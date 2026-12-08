/* What a template asks of each zone of the panel. */
import 'dart:math' as math;
import 'dart:typed_data';
import 'geometry.dart';
import 'js_math.dart';
import 'score.dart';

/* A value for the square at row r, column c of a board of size g. */
typedef CellFn = double Function(int r, int c, BoardSize g);

class PoolStats {
  const PoolStats(this.lmin, this.lmax);
  final double lmin, lmax;
}

sealed class LRule {
  const LRule(this.weight);
  final double weight;
}
class LFromT extends LRule { const LFromT(this.t, super.weight); final CellFn t; }
class LAt extends LRule { const LAt(this.at, super.weight); final double Function(int r, int c, BoardSize g, PoolStats s) at; }

class ZoneRules {
  const ZoneRules({this.l, this.hue, this.orient, this.oneCloth});
  final LRule? l;
  /* The squares whose lightness target is the darkest (t = 0) all take one cloth: the darkest cloth in the darker half
     of the box with a piece for each of them (Chain's links, owner 1 November 2026). */
  final ({double weight})? oneCloth;
  final ({CellFn angle, double weight})? hue;
  final ({CellFn angle, double weight})? orient;
}

class LayoutSpec {
  const LayoutSpec({required this.zones, required this.rules, required this.within, required this.perimeter,
      required this.balance});
  final Uint8List zones;
  final Map<int, ZoneRules> rules;
  final SeamRule within;
  final bool perimeter, balance;

  /* The zones on a board of size g. The map is drawn for Level 1. On any other size each square takes the zone of the
     Level 1 square under its centre (nearest neighbour), the map stretched to fill the board. */
  Uint8List zonesOn(BoardSize g) => g == level1 ? zones : stretchZones(zones, level1, g);
}

Uint8List stretchZones(Uint8List zones, BoardSize from, BoardSize to) {
  final out = Uint8List(to.rows * to.cols);
  for (var r = 0; r < to.rows; r++) {
    final sr = ((r + 0.5) * from.rows / to.rows).floor();
    for (var c = 0; c < to.cols; c++) {
      out[r * to.cols + c] = zones[sr * from.cols + ((c + 0.5) * from.cols / to.cols).floor()];
    }
  }
  return out;
}

Float64List fieldCells(CellFn f, BoardSize g) {
  final out = Float64List(g.rows * g.cols);
  for (var r = 0; r < g.rows; r++) { for (var c = 0; c < g.cols; c++) { out[r * g.cols + c] = f(r, c, g); } }
  return out;
}

abstract final class Ramps {
  static double gradient(int r, int c, BoardSize g, PoolStats s) =>
      s.lmax + (s.lmin - s.lmax) * ((r / (g.rows - 1) + c / (g.cols - 1)) / 2);
  static double gradientT(int r, int c, BoardSize g) => 1 - (r / (g.rows - 1) + c / (g.cols - 1)) / 2;
  static double medallion(int r, int c, BoardSize g) {
    final cr = (g.rows - 1) / 2, cc = (g.cols - 1) / 2;
    return jsHypot2(r - cr, c - cc) / jsHypot2(cr, cc);
  }
  static double wave(int r, int c, BoardSize g) => const [1.0, 0.5, 0.0, 1.0][((r + c) % 8) ~/ 2];
  static double cross(int r, int c, BoardSize g) {
    final x = c / (g.cols - 1), y = r / (g.rows - 1);
    return math.min(1.0, math.min((x - y).abs(), (x + y - 1).abs()) / 0.4);
  }
  /* A chessboard, the top-left square light. */
  static double chess(int r, int c, BoardSize g) => (r + c).isEven ? 1 : 0;
  static double spectrumHue(int r, int c, BoardSize g) => 200 - 180 * (c / (g.cols - 1));
  /* Dark rows and light rows in turn, the top row dark, so the rows along the edge stand off the mount. */
  static double stripes(int r, int c, BoardSize g) => r.isEven ? 0 : 1;
  /* The quilters' Chevron: light, mid and dark bands two squares deep, dipping to a V in the middle column(s). */
  static double zigzag(int r, int c, BoardSize g) =>
      const [1.0, 0.5, 0.0][((r + (c - (g.cols - 1) / 2).abs().floor()) % 6) ~/ 2];
  /* The Single Irish Chain (owner, 1 November 2026): nine-patch blocks of five dark squares (an X: the centre and the
     four corners) set between plain light blocks, so the dark squares run in diagonal chains six squares apart both
     ways and cross as a five-square X every third square along each chain. The middle square (the upper-left of the
     middle ones on an even side) is a crossing. No two chain squares share a side, so one dark cloth can make every
     link. */
  static double chain(int r, int c, BoardSize g) {
    final dr = r - (g.rows - 1) ~/ 2, dc = c - (g.cols - 1) ~/ 2;
    return (dr + dc) % 6 == 0 || (dr - dc) % 6 == 0 ? 0 : 1;
  }
  /* One mountain under a light sky (owner, 8 December 2026): Chain's two diagonals that run down from its middle crossing
     (row (rows − 1) ~/ 2, column (cols − 1) ~/ 2), one square out per row, and every square on or under them, are the
     mountain; the rest is sky, the lightest (1). One peak at any size. The mountain is darkest along the bottom row
     (0), lighter row by row up to the peak (0.5), so the peak still stands darker than the sky. */
  static double mountain(int r, int c, BoardSize g) {
    final peak = (g.rows - 1) ~/ 2, below = r - peak;
    if (below < 0 || (c - (g.cols - 1) ~/ 2).abs() > below) return 1;
    return mountainPeak * (g.rows - 1 - r) / (g.rows - 1 - peak);
  }
  /* Mountain's peak, between its bottom row (0) and the sky (1). */
  static const double mountainPeak = 0.5;
}
