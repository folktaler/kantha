/* A template and a box of cloth become the
   objective the solver minimises. The two sorts break ties by original order, as
   JavaScript's stable sort did. */
import 'dart:math' as math;
import 'dart:typed_data';
import 'cam16.dart';
import 'geometry.dart';
import 'score.dart';
import 'spec.dart';
import 'tuned.dart';

/* The thresholds, each on its own measure. lTarget 25 L* (a seam's lightness gap) and frameLTarget 30 L* are design
   choices with no published source. deTarget, a seam's colour difference, is 15.8 CAM16-UCS ΔE′: it keeps, over the 90
   cloths of the Sample box, the tuning pool and the 47 factory cloths, the same share of pairs under it as the 20 in
   CIE76 ΔE*ab it replaces did (9.3%). That 20 had no published source either. */
Weights baseWeightsWith(double lightness) => Weights(clump: 100, contrast: 1, lightness: lightness, printClash: 60,
    printFrame: 4, balance: 50, deTarget: 15.8, lTarget: 25, frameLTarget: 30);
/* wFit weighs the squared lightness error (L*²). 0.05, tuned on 1 November 2026 on the tuning boxes only (tool/
   pattern_sweep.dart's held-out boxes untouched; 36 board sizes, seed 1), against the clump weight of 100: of 0.05,
   0.1, 0.2, 0.4 and 0.8, the rules passed 94.1, 94.8, 94.6, 94.4 and 94.1% of cases and no same-cloth neighbours held
   in 99.8, 98.7, 95.4, 86.2 and 77.3%. 0.05 keeps the owner's no-neighbours rule best for 0.7 points of passes.
   wHue weighs Spectrum's squared hue error (degrees²), 0.001. With an uncoloured cloth costing max(the box's run, 180)
   on the hue line (1 November 2026), the pattern sweep passed 800 of 800 tuning units and 400 of 400 held-out, with no
   same-cloth neighbours on 100% of boards. */
const double wFit = 0.05, wHue = 0.001;
const double _canvasClearance = 25, _wPerimeter = 20;

PoolStats _statsOf(Pool pool, List<int> members) {
  var lmin = double.infinity, lmax = double.negativeInfinity;
  for (final i in members) { lmin = math.min(lmin, pool.lightness[i]); lmax = math.max(lmax, pool.lightness[i]); }
  return PoolStats(lmin, lmax);
}

class ObjectiveInput {
  const ObjectiveInput({required this.pool, required this.edge, required this.members, required this.mount,
      required this.stock, this.size, this.lightnessWeight, this.seamOverride});
  final Pool pool;
  // Kept on purpose, with Compiled.anchors and Objective.boundary, though no template here scores them now: other
  // projects read them.
  final List<double?> edge;
  final List<int> members;
  final Mount mount;
  final List<int> stock;
  /* The board; null is Level 1's. */
  final BoardSize? size;
  final double? lightnessWeight;
  final SeamRule? seamOverride;
}

enum Unfillable { fewPieces, noChainCloth }

class Compiled {
  const Compiled(this.obj, this.pool, this.fills, this.why, this.anchors);
  final Objective obj;
  final Pool pool;
  final bool fills;
  final Unfillable? why;
  final Map<int, int> anchors;
}

/* A zone made of one cloth (Chain's links): its squares on `size`, those where its lightness field is 0, and the cloth
   that takes them, the darkest member at or below the middle of the box's lightness with a piece for each square (-1
   when none has). With no `stock`, the cloth it would take given the pieces (the start page, start.dart). */
({List<int> squares, int cloth}) oneClothOf(LayoutSpec spec, int zone, Pool pool, List<int> members, BoardSize size,
    {List<int>? stock}) {
  final zones = spec.zonesOn(size), t = fieldCells((spec.rules[zone]!.l! as LFromT).t, size);
  final squares = [for (var i = 0; i < zones.length; i++) if (zones[i] == zone && t[i] == 0) i];
  var lmin = double.infinity, lmax = double.negativeInfinity;
  for (final i in members) { lmin = math.min(lmin, pool.lightness[i]); lmax = math.max(lmax, pool.lightness[i]); }
  final mid = (lmin + lmax) / 2;
  var cloth = -1;
  for (final i in members) {
    if ((stock != null && stock[i] < squares.length) || pool.lightness[i] > mid) continue;
    if (cloth < 0 || pool.lightness[i] < pool.lightness[cloth]) cloth = i;
  }
  return (squares: squares, cloth: cloth);
}

Compiled compile(LayoutSpec spec, ObjectiveInput input) {
  final size = input.size ?? level1, rows = size.rows, cols = size.cols, cells = rows * cols;
  if (rows < 2 || cols < 2) throw ArgumentError('a board is at least 2 × 2 squares, not $rows × $cols');
  final zones = spec.zonesOn(size);
  final members = input.members, mount = input.mount, stock = input.stock;
  final s = _statsOf(input.pool, members);
  final weights = baseWeightsWith(input.lightnessWeight ?? Tuned.lightness);
  final pairs = pairsFor(rows, cols, edgeOffsets);
  final obj = newObjective(rows: rows, cols: cols, pairs: pairs, weights: weights, balance: spec.balance);
  final anchors = <int, int>{};
  Unfillable? why;
  void refuse(Unfillable reason) => why ??= reason;

  for (var p = 0; p < pairs.length; p++) {
    final (a, b) = pairs[p];
    if (zones[a] != zones[b]) obj.boundary[p] = 1;
    final r = seamOf(input.seamOverride ?? spec.within, weights);
    obj.seamLTarget[p] = r.lTarget; obj.seamL[p] = r.l; obj.seamDE[p] = r.de; obj.seamFrame[p] = r.frame;
  }

  final zoneIds = zones.toSet().toList()..sort();
  List<int> cellsIn(int z) => [for (var i = 0; i < cells; i++) if (zones[i] == z) i];

  void ensureL() { if (obj.targetL == null) { obj.targetL = Float64List(cells); obj.wL = Float64List(cells); } }
  void ensureHue() { if (obj.targetHue == null) { obj.targetHue = Float64List(cells); obj.wHue = Float64List(cells); } }
  void ensureOrient() { if (obj.targetOrient == null) { obj.targetOrient = Float64List(cells); obj.wOrient = Float64List(cells); } }

  for (final z in zoneIds) {
    final rules = spec.rules[z] ?? const ZoneRules();
    final zone = cellsIn(z);
    final lr = rules.l;
    if (lr != null) {
      ensureL();
      final t = lr is LFromT ? fieldCells(lr.t, size) : null;
      for (final i in zone) {
        obj.targetL![i] = t != null ? s.lmin + t[i] * (s.lmax - s.lmin) : (lr as LAt).at(i ~/ cols, i % cols, size, s);
        obj.wL![i] = lr.weight;
      }
    }
    final hr = rules.hue;
    if (hr != null) {
      ensureHue();
      final t = fieldCells(hr.angle, size);
      // Spectrum runs from the box's coolest coloured cloth to its warmest, as Gradient runs from its lightest to its
      // darkest: CAM16 hue, the circle cut in the purples where the box has no hue (purpleCut), and the drawn 200° to 20°
      // stretched onto the box's own run along that line.
      final hues = [for (final i in members) if (coloured(input.pool.lab[i])) ucsOf(input.pool.lab[i]).hue];
      final cut = purpleCut(hues), line = [for (final h in hues) hueOnLine(h, cut)];
      final cool = line.isEmpty ? 0.0 : line.reduce(math.max), warm = line.isEmpty ? 0.0 : line.reduce(math.min);
      for (final i in zone) { obj.targetHue![i] = warm + (t[i] - 20) / 180 * (cool - warm); obj.wHue![i] = hr.weight; }
      obj.hueExclude ??= [for (final l in input.pool.lab) !coloured(l)];
      obj.hueCut = cut;
      // An uncoloured cloth costs at least as much as the farthest a coloured one can be: 180, as it always was, or the
      // box's own run from warm to cool where that is wider.
      obj.hueExcludeGap = math.max(cool - warm, 180);
    }
    final or = rules.orient;
    if (or != null) {
      ensureOrient();
      final t = fieldCells(or.angle, size);
      for (final i in zone) { obj.targetOrient![i] = t[i]; obj.wOrient![i] = or.weight; }
    }
  }

  for (final z in zoneIds) {
    final rules = spec.rules[z];
    final one = rules?.oneCloth, lr = rules?.l;
    if (one != null && lr is LFromT) {
      final (squares: links, :cloth) = oneClothOf(spec, z, input.pool, members, size, stock: stock);
      final best = cloth;
      if (best < 0) {
        refuse(Unfillable.noChainCloth);
      } else {
        anchors[z] = best;
        obj.pin ??= Int32List(cells)..fillRange(0, cells, -1);
        obj.pinWeight = one.weight;
        // The links' lightness target is the pinned cloth's own, so the fit and the pin ask for the same thing.
        for (final i in links) { obj.pin![i] = best; obj.targetL![i] = input.pool.lightness[best]; }
      }
    }
  }

  if (spec.perimeter) {
    final edgeCells = Uint8List(cells);
    for (var i = 0; i < cells; i++) {
      final r = i ~/ cols, c = i % cols;
      if (r == 0 || c == 0 || r == rows - 1 || c == cols - 1) edgeCells[i] = 1;
    }
    obj.perimeter = Perimeter(groundL: canvasL(mount), clearance: _canvasClearance, weight: _wPerimeter, cells: edgeCells);
  }

  return Compiled(obj, input.pool, why == null, why, anchors);
}
