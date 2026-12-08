/* Does each pattern look like its name? (plan: pattern checks, owner 31 October 2026; rewritten 1 November 2026 after an
   independent audit of the statistics.) One rule or a few per pattern, read from what the pattern is meant to look
   like, each threshold fixed here before any run. Plus, for every pattern: no two edge-adjacent squares of one cloth,
   when the box holds at least [apartFrom] cloths.

   Each case has one of three outcomes: it passes, it fails, or the box cannot make the pattern at all (the studio
   refuses to fill it, or no arrangement of the box's pieces could meet the rule: a bound from the pieces alone, worked
   out below rule by rule). The bar is never lowered to what a box can give.

   Two baselines are judged by the same rules: a random arrangement of the same pieces, and a sorted one (the pieces
   sorted by lightness, or hue, dealt in the pattern's target order, no search). The solver must beat both.

   Pure Dart, no Flutter and no files, so another app can judge its own boards with it. The boxes these rules were
   tuned and checked on are read from files in test/solver/pattern_rules.dart, which re-exports this file;
   test/solver/pattern_checks_test.dart (the quick subset, every run) and tool/pattern_sweep.dart (every size, every
   box, the tables) use both. */
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'cam16.dart';
import 'compile.dart';
import 'geometry.dart';
import 'hue.dart';
import 'layouts.dart';
import 'score.dart';
import 'spec.dart';

// ---- The thresholds, fixed on 1 November 2026 before any run of these rules. ----

/* Somers' d of the squares' lightness given their target (Somers 1962): over every pair of squares the target puts at
   different levels, the share ordered as the target orders them minus the share ordered against it. Pairs the target
   ties are left out, so a board that follows its target exactly scores 1 whatever the target's ties; ties in lightness
   (two pieces of one cloth) count as neither. The bar, 0.5, is the Kendall-scale value of the usual "strong" Spearman
   correlation, 0.7: under a bivariate normal, Spearman 0.7 is Pearson 2 sin(0.7π/6) = 0.717 and Kendall
   (2/π) arcsin(0.717) = 0.51 (Greiner's relation). At d = 0.5, pairs in the target's order outnumber pairs against it
   three to one. */
const double minSomersD = 0.5;

/* The lightness patterns' second rule: the squares the target puts in its lightest third are lighter on average than
   those it puts in its darkest third, by at least this share of the gap the target itself asks for there. A design
   choice with no published source. */
const double separationShare = 0.5;

/* Chess: the median seam's lightness gap, at least the objective's lTarget, 25 L*. A design choice with no
   published source (about a quarter of the L* scale). */
const double seamL = 25;

/* Chess: the light and the dark squares keep to their own colour of the chessboard: of all seams, |light-on-even minus
   light-on-odd| / seams at least this. A true chessboard is 1; a random board is near 0. A design choice. */
const double checkerConsistency = 0.8;

/* The no-same-neighbour rule applies when the box holds at least this many cloths. */
const int apartFrom = 6;

/* Spectrum ranks only coloured squares (CAM16 chroma ≥ minChroma, 11.5, a design choice); fewer than this and the
   box cannot make it. */
const int spectrumMinSquares = 6;

// ---- Statistics. ----

/* Somers' d of y given x (Somers 1962): (concordant − discordant) / pairs not tied on x. NaN when x is constant. */
double somersD(List<double> y, List<double> x) {
  var s = 0, untied = 0;
  for (var i = 0; i < x.length; i++) {
    for (var j = i + 1; j < x.length; j++) {
      final dx = x[j] - x[i];
      if (dx == 0) continue;
      untied++;
      final dy = y[j] - y[i];
      if (dy != 0) s += (dx > 0) == (dy > 0) ? 1 : -1;
    }
  }
  return untied == 0 ? double.nan : s / untied;
}

/* The highest Somers' d any arrangement of these pieces can reach against target x: two squares holding pieces of one
   lightness tie, and only pairs the target also ties can hide those ties. So d ≤ 1 − (ties the pieces force, less all
   the pairs the target ties) / pairs not tied on x, the forced ties being the fewest any choice of n of the pieces can
   make (spread as evenly as stock allows over the lightness values). */
double maxSomersD(List<double> x, Map<double, int> piecesByValue) {
  final n = x.length;
  final caps = piecesByValue.values.toList()..sort();
  final take = List<int>.filled(caps.length, 0);
  var left = n;
  for (var k = 0; k < caps.length; k++) {
    final even = (left / (caps.length - k)).floor();
    take[k] = math.min(caps[k], even);
    left -= take[k];
  }
  // whatever the even split could not place goes on the largest stocks, one at a time
  for (var k = caps.length - 1; k >= 0 && left > 0; k--) {
    final more = math.min(caps[k] - take[k], left);
    take[k] += more;
    left -= more;
  }
  if (left > 0) return double.nan;
  int c2(int k) => k * (k - 1) ~/ 2;
  final forced = take.fold(0, (a, k) => a + c2(k));
  final groups = <double, int>{};
  for (final v in x) { groups[v] = (groups[v] ?? 0) + 1; }
  final xTied = groups.values.fold(0, (a, k) => a + c2(k));
  final untied = c2(n) - xTied;
  if (untied == 0) return double.nan;
  return 1 - math.max(0, forced - xTied) / untied;
}

/* The Wilson score interval for k successes in n (Brown, Cai and DasGupta 2001), at 95% (z = 1.96). */
({double lo, double hi}) wilson(int k, int n, [double z = 1.96]) {
  if (n == 0) return (lo: double.nan, hi: double.nan);
  final p = k / n, z2 = z * z, den = 1 + z2 / n;
  final mid = (p + z2 / (2 * n)) / den, half = z * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n)) / den;
  return (lo: math.max(0, mid - half), hi: math.min(1, mid + half));
}

double _mean(Iterable<double> v) => v.isEmpty ? double.nan : v.reduce((a, b) => a + b) / v.length;
double _median(List<double> v) { final s = List.of(v)..sort(); final n = s.length; return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2; }

/* The check's own hue measure, coded apart from the solver's: CAM16 hue (Li et al. 2017) straight from
   material_color_utilities, on a line cut where Spectrum is defined to cut it: in the purples, the arc no wavelength
   makes (from the spectrum locus's 380 nm end at 331.8° round through 0° to its 700 nm end at 19.3°), at the middle
   of the widest stretch of that arc holding none of the box's own coloured hues. Higher is cooler. */
double camHue(Lab lab) {
  final wp = ColorUtils.whitePointD65();
  final fy = (lab.l + 16) / 116;
  return Cam16.fromXyzInViewingConditions(wp[0] * _finv(fy + lab.a / 500), wp[1] * _finv(fy),
      wp[2] * _finv(fy - lab.b / 200), ViewingConditions.sRgb).hue;
}
double _finv(double t) => t > 6 / 29 ? t * t * t : 3 * (6 / 29) * (6 / 29) * (t - 4 / 29);
double checkCut(List<double> hues) {
  const from = 331.8, to = 379.3;
  final inside = [for (final h in hues) h < from ? h + 360 : h].where((h) => h > from && h < to).toList()..sort();
  var at = (from + to) / 2, wide = -1.0, prev = from;
  for (final h in [...inside, to]) {
    if (h - prev > wide) { wide = h - prev; at = (h + prev) / 2; }
    prev = h;
  }
  return at >= 360 ? at - 360 : at;
}
double onCheckLine(double h, double cut) => h > cut ? h - 360 : h;

// ---- Bounds from the box's own pieces. ----

/* The most squares of `region` one cloth can take with none of them beside another (the no-same-neighbour rule): an
   independent set of the region's neighbour pairs, so at most the region's size less a largest matching of them (each
   matched pair holds at most one square of the set). The matching is over the orthogonal pairs alone, a bipartite
   graph, by Kuhn's augmenting paths; a matching of fewer pairs only loosens the bound. */
int apartCap(List<int> region, Objective obj) {
  final inRegion = region.toSet(), cols = obj.cols;
  final next = <int, List<int>>{};
  for (final (a, b) in obj.pairs) {
    if (!inRegion.contains(a) || !inRegion.contains(b)) continue;
    if ((a ~/ cols - b ~/ cols).abs() + (a % cols - b % cols).abs() != 1) continue;
    final even = ((a ~/ cols) + (a % cols)).isEven ? a : b, odd = even == a ? b : a;
    (next[even] ??= []).add(odd);
  }
  final partner = <int, int>{};
  bool augment(int u, Set<int> seen) {
    for (final v in next[u] ?? const <int>[]) {
      if (!seen.add(v)) continue;
      final w = partner[v];
      if (w == null || augment(w, seen)) { partner[v] = u; return true; }
    }
    return false;
  }
  var matched = 0;
  for (final u in next.keys) { if (augment(u, <int>{})) matched++; }
  return region.length - matched;
}

/* The least (`darkest`) or the greatest mean lightness `size` squares can have from the box's pieces, at least `need`
   of them from the cloths `first` allows, each cloth at most `cap` squares: the extreme `need` of `first`'s pieces,
   then the extreme of what is left. Null when the pieces cannot fill them. */
double? extremeMean(List<double> l, List<int> stock, List<int> members, int size,
    {required bool darkest, int need = 0, bool Function(int f)? first, int? cap}) {
  final order = [...members]..sort((a, b) => darkest ? l[a].compareTo(l[b]) : l[b].compareTo(l[a]));
  final left = {for (final f in members) f: cap == null ? stock[f] : math.min(stock[f], cap)};
  var sum = 0.0, placed = 0;
  void take(Iterable<int> from, int upTo) {
    for (final f in from) {
      if (placed >= upTo) return;
      final k = math.min(left[f]!, upTo - placed);
      sum += k * l[f]; placed += k; left[f] = left[f]! - k;
    }
  }
  if (need > 0) { take(order.where(first!), need); if (placed < need) return null; }
  take(order, size);
  return placed < size ? null : sum / size;
}

// ---- The verdict on one board. ----

enum Outcome { pass, fail, cannot }

/* One measured quantity of a rule: its value on the board, its bar, and `perfect`, the rule's own aim for it: what the
   pattern asks for when it is met in full, fixed by the rule, never what a box's pieces can reach (owner, 10 November
   2026). For a quantity that must stay under its bar, perfect is below the bar; where perfect equals the bar the
   quantity is met or not. The aims: Somers' d 1; separation the whole light-to-dark gap the target asks for (the bar
   is [separationShare] of it); the median seam 2 × [seamL], 50 L*, a design choice with no published source; the
   checker 1. For a caller grading how far a board clears its bar; no
   outcome depends on it. */
typedef Term = ({String name, double value, double bar, double perfect});

class Verdict {
  Verdict(this.outcome, this.stat, this.detail, [this.terms = const []]);
  final Outcome outcome;
  /* The rule's main statistic (Somers' d, a share, a consistency, a seam gap). */
  final double stat;
  final String detail;
  /* Empty only when the outcome is cannot; a pass or a fail always carries at least one. */
  final List<Term> terms;
  bool get passes => outcome == Outcome.pass;
}

Verdict _cannot(String why) => Verdict(Outcome.cannot, double.nan, why);

class Judged {
  Judged(this.rule, this.repeats, this.apartApplies);
  final Verdict rule;
  final int repeats;
  final bool apartApplies;
  bool get apart => repeats == 0;
}

/* The pieces of a box, one entry per piece. */
List<int> piecesOf(List<int> stock, List<int> members) => [for (final i in members) for (var k = 0; k < stock[i]; k++) i];

Map<double, int> _byValue(List<double> v, List<int> stock, List<int> members) {
  final out = <double, int>{};
  for (final i in members) { if (stock[i] > 0) out[v[i]] = (out[v[i]] ?? 0) + stock[i]; }
  return out;
}

/* A lightness pattern: Somers' d of lightness given the target, and the light-third-against-dark-third separation.
   Public so a caller can judge a board's lightness against its pattern's own target beside rules of its own. A model
   with no lightness target, or none weighted, cannot be judged by it. */
Verdict lightnessRule(Compiled m, List<int> grid, List<int> stock, List<int> members, {bool apart = false}) {
  final t = m.obj.targetL, w = m.obj.wL, l = m.pool.lightness;
  if (t == null || w == null) return _cannot('no lightness target');
  final idx = [for (var i = 0; i < grid.length; i++) if (w[i] > 0) i];
  if (idx.isEmpty) return _cannot('no square has a lightness target');
  final lt = [for (final i in idx) t[i]], ll = [for (final i in idx) l[grid[i]]];
  final lo = lt.reduce(math.min), hi = lt.reduce(math.max), span = hi - lo;
  if (span == 0) return _cannot('the box has one lightness');
  final top = [for (var k = 0; k < idx.length; k++) if (lt[k] >= lo + 2 * span / 3 - 1e-9) k];
  final bottom = [for (var k = 0; k < idx.length; k++) if (lt[k] <= lo + span / 3 + 1e-9) k];
  final want = _mean(top.map((k) => lt[k])) - _mean(bottom.map((k) => lt[k]));
  // The bound: the lightest pieces in the top third, the darkest in the bottom.
  final pieces = [for (final i in piecesOf(stock, members)) l[i]]..sort();
  final can = top.length + bottom.length > pieces.length ? double.negativeInfinity
      : _mean(pieces.sublist(pieces.length - top.length)) - _mean(pieces.sublist(0, bottom.length));
  final maxD = maxSomersD(lt, _byValue(l, stock, members));
  if (can < separationShare * want) {
    return _cannot('at most ${can.toStringAsFixed(1)} of separation from its pieces, needs ${(separationShare * want).toStringAsFixed(1)}');
  }
  // With the no-same-neighbour rule, a cloth takes at most an independent set of each third.
  if (apart) {
    final topSquares = [for (final k in top) idx[k]], bottomSquares = [for (final k in bottom) idx[k]];
    final hiMean = extremeMean(l, stock, members, top.length, darkest: false, cap: apartCap(topSquares, m.obj));
    final loMean = extremeMean(l, stock, members, bottom.length, darkest: true, cap: apartCap(bottomSquares, m.obj));
    final apartCan = hiMean == null || loMean == null ? double.negativeInfinity : hiMean - loMean;
    if (apartCan < separationShare * want) {
      return _cannot('at most ${apartCan.toStringAsFixed(1)} of separation with no cloth beside itself, needs '
          '${(separationShare * want).toStringAsFixed(1)}');
    }
  }
  if (maxD < minSomersD) return _cannot('at most d ${maxD.toStringAsFixed(2)} from its pieces');
  final d = somersD(ll, lt);
  final got = _mean(top.map((k) => ll[k])) - _mean(bottom.map((k) => ll[k]));
  final ok = d >= minSomersD && got >= separationShare * want;
  return Verdict(ok ? Outcome.pass : Outcome.fail, d,
      'd ${d.toStringAsFixed(2)}, separation ${got.toStringAsFixed(1)} of ${want.toStringAsFixed(1)}', [
    (name: 'd', value: d, bar: minSomersD, perfect: 1),
    (name: 'separation', value: got, bar: separationShare * want, perfect: want),
  ]);
}

/* Chess. The bound: a seam reaches [seamL] only between two pieces that far apart in lightness, so a square
   whose cloth has no such partner in the box spoils every seam it touches, at least one each; if those squares must
   be more than half the seams, the median cannot reach it. */
Verdict _seamRule(Compiled m, List<int> grid, List<int> stock, List<int> members) {
  final l = m.pool.lightness, cols = m.obj.cols, pairs = m.obj.pairs;
  final partnered = [for (final i in members) if (stock[i] > 0 && members.any((j) => stock[j] > 0 && (l[i] - l[j]).abs() >= seamL)) i];
  final open = partnered.fold(0, (a, i) => a + stock[i]);
  final lonely = math.max(0, grid.length - open);
  if (lonely > pairs.length / 2) return _cannot('$lonely squares must take cloth with no partner ${seamL.round()} L* away');
  // The median reaches seamL only if half the seams do. A seam that far apart has, for any lightness t, an end below t
  // or an end at least t + seamL (if its darker end is not below t, its lighter end is at least t + seamL). So the
  // squares holding those pieces touch every such seam, and those seams number at most the seams of that many
  // squares, the best-placed ones counted; the bound is the least over t.
  final degree = List<int>.filled(grid.length, 0);
  for (final (a, b) in pairs) { degree[a]++; degree[b]++; }
  degree.sort((a, b) => b.compareTo(a));
  final have = [for (final i in members) if (stock[i] > 0) i];
  var most = pairs.length;
  for (final t in [for (final i in have) ...[l[i], l[i] - seamL + 1e-9]]) {
    final k = math.min(grid.length, have.where((i) => l[i] < t || l[i] >= t + seamL).fold(0, (a, i) => a + stock[i]));
    most = math.min(most, degree.take(k).fold(0, (a, b) => a + b));
  }
  final need = (pairs.length / 2).ceil();
  if (most < need) return _cannot('at most $most seams ${seamL.round()} L* apart from its pieces, needs $need');
  final gaps = <double>[];
  var pos = 0, neg = 0;
  for (final (a, b) in pairs) {
    gaps.add((l[grid[a]] - l[grid[b]]).abs());
    final even = ((a ~/ cols) + (a % cols)).isEven ? a : b, odd = even == a ? b : a;
    final d = l[grid[even]] - l[grid[odd]];
    if (d > 0) { pos++; } else if (d < 0) { neg++; }
  }
  final median = _median(gaps), checker = (pos - neg).abs() / pairs.length;
  final detail = 'median seam ${median.toStringAsFixed(1)} (needs ${seamL.round()}), checker ${checker.toStringAsFixed(2)}';
  final ok = median >= seamL && checker >= checkerConsistency;
  return Verdict(ok ? Outcome.pass : Outcome.fail, checker, detail, [
    (name: 'median seam', value: median, bar: seamL, perfect: 2 * seamL),
    (name: 'checker', value: checker, bar: checkerConsistency, perfect: 1),
  ]);
}

/* Spectrum: cool on the left to warm on the right. Somers' d of the coloured squares' warmth (lower on the check's hue
   line) given their column. */
Verdict _spectrum(Compiled m, List<int> grid, List<int> stock, List<int> members) {
  final lab = m.pool.lab, cols = m.obj.cols;
  bool coloured(int f) => ucsOf(lab[f]).c >= minChroma;
  final colouredPieces = members.where(coloured).fold(0, (a, i) => a + stock[i]);
  if (colouredPieces < spectrumMinSquares) return _cannot('$colouredPieces coloured pieces');
  final hues = {for (final i in members) if (coloured(i)) i: camHue(lab[i])};
  if (hues.values.toSet().length < 2) return _cannot('one hue');
  final cut = checkCut(hues.values.toList());
  final idx = [for (var i = 0; i < grid.length; i++) if (coloured(grid[i])) i];
  if (idx.length < spectrumMinSquares) {
    return Verdict(Outcome.fail, double.nan, '${idx.length} coloured squares',
        [(name: 'coloured squares', value: idx.length.toDouble(), bar: spectrumMinSquares.toDouble(), perfect: spectrumMinSquares.toDouble())]);
  }
  final d = somersD([for (final i in idx) -onCheckLine(hues[grid[i]]!, cut)], [for (final i in idx) (i % cols).toDouble()]);
  return Verdict(d >= minSomersD ? Outcome.pass : Outcome.fail, d, 'd ${d.toStringAsFixed(2)} over ${idx.length} coloured squares',
      [(name: 'd', value: d, bar: minSomersD, perfect: 1)]);
}

/* The Single Irish Chain's links: the squares its own target makes darkest. Every one of them one cloth (owner,
   1 November 2026). The bound: a cloth with a piece for every link. */
Verdict _chain(Compiled m, List<int> grid, List<int> stock, List<int> members, BoardSize g) {
  final t = targetMap(LayoutKey.chain, g);
  final links = [for (var i = 0; i < grid.length; i++) if (t[i] == 0) i];
  if (!members.any((f) => stock[f] >= links.length)) return _cannot('no cloth has ${links.length} pieces for the links');
  // The separation, with the links one cloth: that cloth's lightness under the ground's, the ground from the pieces
  // left, each cloth of it at most an independent set of the ground under the no-same-neighbour rule; the best cloth.
  final l = m.pool.lightness, tl = m.obj.targetL!;
  final ground = [for (var i = 0; i < grid.length; i++) if (t[i] != 0) i];
  if (links.isNotEmpty && ground.isNotEmpty) {
    final want = _mean(ground.map((i) => tl[i])) - _mean(links.map((i) => tl[i]));
    final cap = members.length >= apartFrom ? apartCap(ground, m.obj) : null;
    var best = double.negativeInfinity;
    for (final c in members.where((f) => stock[f] >= links.length)) {
      final left = [for (final f in members) f == c ? stock[f] - links.length : stock[f]];
      final hi = extremeMean(l, [for (var f = 0; f < stock.length; f++) members.contains(f) ? left[members.indexOf(f)] : 0],
          members, ground.length, darkest: false, cap: cap);
      if (hi != null) best = math.max(best, hi - l[c]);
    }
    if (best < separationShare * want) {
      return _cannot('at most ${best.toStringAsFixed(1)} of separation with the links one cloth, needs '
          '${(separationShare * want).toStringAsFixed(1)}');
    }
  }
  final v = lightnessRule(m, grid, stock, members);
  if (v.outcome == Outcome.cannot) return v;
  final kinds = {for (final i in links) grid[i]}.length;
  return Verdict(v.passes && kinds == 1 ? Outcome.pass : Outcome.fail, v.stat, '${v.detail}, links of $kinds cloth', v.terms);
}

Verdict ruleFor(LayoutKey key, Compiled m, List<int> grid, List<int> stock, List<int> members, BoardSize g) {
  switch (key) {
    case LayoutKey.contrast: return _seamRule(m, grid, stock, members);
    case LayoutKey.spectrum: return _spectrum(m, grid, stock, members);
    case LayoutKey.chain: return _chain(m, grid, stock, members, g);
    default: return lightnessRule(m, grid, stock, members, apart: members.length >= apartFrom);
  }
}

int repeatsOf(List<int> grid, Objective obj) => obj.pairs.where((p) => grid[p.$1] == grid[p.$2]).length;

Judged judge(LayoutKey key, Compiled m, List<int> grid, List<int> stock, List<int> members, BoardSize g) =>
    Judged(ruleFor(key, m, grid, stock, members, g), repeatsOf(grid, m.obj), members.length >= apartFrom);

// ---- The two baselines. ----

/* A random arrangement of the same pieces: n drawn without replacement from the box's pieces, in a random order. */
List<int> randomGrid(List<int> stock, List<int> members, int n, int seed) {
  final pieces = piecesOf(stock, members)..shuffle(math.Random(seed));
  return pieces.take(n).toList();
}

/* n of the pieces, ordered by `key`, spread evenly over that order (its two ends included). */
List<int> _spread(List<int> pieces, double Function(int f) key, int n) {
  final s = List.of(pieces)..sort((a, b) { final c = key(a).compareTo(key(b)); return c != 0 ? c : a.compareTo(b); });
  if (n == 1) return [s.first];
  return [for (var k = 0; k < n; k++) s[(k * (s.length - 1) / (n - 1)).round()]];
}

List<int> _deal(List<double> target, List<int> chosen) {
  final order = [for (var i = 0; i < target.length; i++) i]
    ..sort((a, b) { final c = target[a].compareTo(target[b]); return c != 0 ? c : a.compareTo(b); });
  final grid = List<int>.filled(target.length, -1);
  for (var k = 0; k < order.length; k++) { grid[order[k]] = chosen[k]; }
  return grid;
}

/* The sorted baseline: no search. A lightness pattern takes n pieces spread evenly over the box's lightness and deals
   them in its target's order (lightest piece to the lightest target); Spectrum does the same with the solver's own hue
   targets on a CAM16 hue line. */
List<int>? sortedGrid(LayoutKey key, Compiled m, List<int> stock, List<int> members) {
  final n = m.obj.rows * m.obj.cols, pieces = piecesOf(stock, members), lab = m.pool.lab, l = m.pool.lightness;
  if (pieces.length < n) return null;
  switch (key) {
    case LayoutKey.spectrum:
      final cut = purpleCut([for (final f in members) if (coloured(lab[f])) ucsOf(lab[f]).hue]);
      double line(int f) => !coloured(lab[f]) ? 1e9 : hueOnLine(ucsOf(lab[f]).hue, cut);
      return _deal(m.obj.targetHue!, _spread(pieces, line, n));
    default:
      return _deal(m.obj.targetL!, _spread(pieces, (f) => l[f], n));
  }
}

/* A plain pattern's lightness target map (its LFromT) on a board, 0 the darkest. */
Float64List targetMap(LayoutKey key, BoardSize g) => fieldCells((layouts[key]!.rules[0]!.l! as LFromT).t, g);
