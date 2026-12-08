/* The templates. A new one goes at the end: a saved design names its template. */
import 'dart:typed_data';
import 'compile.dart';
import 'geometry.dart';
import 'score.dart';
import 'spec.dart';
import 'tuned.dart';

enum LayoutKey { contrast, gradient, medallion, wave, cross, spectrum, stripes, zigzag, chain, mountain }
const layoutKeys = LayoutKey.values;

/* The template a saved design names, or null for one the studio no longer has (Border, Mixed, Ripple, Diamond, Heart
   and Blocks went on 8 December 2026) or never had. */
LayoutKey? layoutNamed(String name) => LayoutKey.values.asNameMap()[name];

/* The names of those six, as a saved design stores them: a design on one of them is deleted, with its picture (owner,
   8 December 2026). A design naming any other template the studio lacks is only not shown. */
const removedLayouts = {'framed', 'boro', 'blocks', 'medallionPrint', 'heart', 'diamond'};

final Uint8List _plain = Uint8List(cells);

final Map<LayoutKey, LayoutSpec> layouts = {
  LayoutKey.contrast: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.chess, Tuned.fitChess))}, within: const SeamFull(), perimeter: true, balance: true),
  LayoutKey.gradient: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LAt(Ramps.gradient, Tuned.fitGradient))}, within: const SeamNone(), perimeter: false, balance: false),
  LayoutKey.medallion: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.medallion, Tuned.fitCentre))}, within: const SeamNone(), perimeter: false, balance: false),
  LayoutKey.wave: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.wave, Tuned.fitWave))}, within: const SeamNone(), perimeter: true, balance: false),
  LayoutKey.cross: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.cross, Tuned.fitCross))}, within: const SeamNone(), perimeter: true, balance: false),
  LayoutKey.spectrum: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(hue: (angle: Ramps.spectrumHue, weight: wHue))}, within: const SeamNone(), perimeter: true, balance: false),
  LayoutKey.stripes: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.stripes, Tuned.fitStripes))}, within: const SeamNone(), perimeter: true, balance: false),
  LayoutKey.zigzag: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.zigzag, Tuned.fitZigzag))}, within: const SeamNone(), perimeter: false, balance: false),
  LayoutKey.chain: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.chain, Tuned.fitChain), oneCloth: (weight: Tuned.pinWeight))}, within: const SeamNone(), perimeter: false, balance: false),
  LayoutKey.mountain: LayoutSpec(zones: _plain, rules: {0: const ZoneRules(l: LFromT(Ramps.mountain, Tuned.fitMountain))}, within: const SeamNone(), perimeter: false, balance: false),
};

Compiled modelFor(LayoutKey key, ObjectiveInput input) => compile(layouts[key]!, input);
