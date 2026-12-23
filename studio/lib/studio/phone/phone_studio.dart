/* The studio (redesign handover, Screen: Studio), at every width in its column (2026-10-11 one-screen spec): the top
   bar, the board across the whole width on its canvas, and at the foot the dock — its panel over its two tabs. In
   Safari on an iPhone a banner under the top bar says the 7-day rule until she dismisses it (owner, 11 Oct). What the
   controller says comes up as a toast over the dock (decision 10). */
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tabler_icons_next/tabler_icons_next.dart' as tabler;
import '../../l10n/app_localizations.dart';
import '../board.dart';
import '../controller.dart';
import '../pressable.dart';
import '../studio_screen.dart';
import 'dock_cloth.dart';
import 'dock_patterns.dart';
import 'menu_panel.dart';
import 'phone_theme.dart';
import 'phone_toast.dart';
import 'shortfall_banner.dart';
import 'waiting.dart';
import 'wordmark.dart';
import '../../platform/report.dart';

/* The dock's tabs, left to right: Cloth box · Design (owner, 19 Oct). Design is the patterns. Preview, with Mount and
   Zoom, is gone (his pick, 8 November 2026): the board always shows at its fitted size, on the plain panel. */
enum DockTab { cloth, patterns }

/* The dock's fixed heights; the toast stands 14 px over them and the home indicator. The panel is the Design tab's
   height at normal text size (8 + the 124 px tiles + 4 + the 44 px Show stitches row, owner 21 Oct), on every tab,
   so the board keeps its size from tab to tab. */
const dockPanelHeight = 180.0, dockTabsHeight = 48.0, toastGap = 14.0;
/* The panel is taller by Rows and Columns (owner, 31 Oct 2026), on every tab, so both are in sight without scrolling:
   one line of 52 px where both fit side by side (boardSizeLine), else Rows over Columns, 96 px. */
double dockPanelFor(BoardSizeLine line) => dockPanelHeight + (line.oneLine ? 52 : 96);
/* What a short window keeps of each, so the board and the patterns both stay in sight (a phone on its side): the canvas
   120 px, the panel its pattern tiles (8 + 124 + 4). Short of both, everything under the Safari banner scrolls. */
const canvasLeast = 120.0, panelLeast = 136.0;
/* The canvas's padding around the board: 16 px each side; 24 over and under on A4, which has the 4 cm line over the
   sheet in 32 px, and 8 on any other size, which has none. */
EdgeInsets canvasPadding(bool onA4) => EdgeInsets.symmetric(horizontal: 16, vertical: onA4 ? 24 : 8);
const scaleLineRoom = 32.0;
/* The wordmark's width in the top bar where there is room (owner's agreed mock-up, 23 December 2026). */
const wordmarkWidth = 146.0;
/* The most that large system text grows Open, Save and Share's words: at 1.5 the icon, its 2 px and the 14 px line come
   to 43 of the bar's 48. */
const barWordScaleMost = 1.5;
/* The open tab's line along its top (owner, 23 December 2026). */
const tabLine = 3.0;

/* A 1 px line along one edge, drawn over the box rather than taking room in it. */
BoxDecoration _edge({bool top = false}) => BoxDecoration(
    border: top ? const Border(top: BorderSide(color: PhonePalette.border)) : const Border(bottom: BorderSide(color: PhonePalette.border)));

class PhoneStudio extends StatefulWidget {
  const PhoneStudio({super.key, required this.controller, required this.actions, required this.toaster,
      this.safariOnIphone = false});
  final StudioController controller;
  final StudioActions actions;
  final Toaster toaster;
  /* Safari on an iPhone, not opened from the Home Screen (lib/platform/browser.dart). */
  final bool safariOnIphone;

  /* The setting that says she dismissed the Safari banner in this browser: when, as an ISO time. */
  static const safariSeenKey = 'safariBannerSeen';

  @override
  State<PhoneStudio> createState() => _PhoneStudioState();
}

class _PhoneStudioState extends State<PhoneStudio> {
  StudioController get c => widget.controller;
  DockTab _tab = DockTab.patterns;
  /* Each part's Tab order, made once rather than on every build. The studio's: ≡, then the open menu's rows, then the
     rest top to bottom. */
  final _studioOrder = OrderedTraversalPolicy(), _topOrder = ReadingOrderTraversalPolicy(),
      _canvasOrder = ReadingOrderTraversalPolicy(), _panelOrder = ReadingOrderTraversalPolicy(),
      _tabsOrder = ReadingOrderTraversalPolicy();
  late int _notes;
  Size? _pane;
  bool _safari = false;
  final _shortfallKey = GlobalKey();
  /* The shortfall banner's laid-out height (_measureShortfall); 0 until it has been laid out once. */
  double _shortfall = 0;
  /* The Menu, open over everything under the top bar (menu_panel.dart). */
  bool _menu = false;
  final _menuFocus = FocusNode(debugLabel: 'menu');

  @override
  void initState() {
    super.initState();
    // Counted now, so the first note after the studio is built is said.
    _notes = c.notes;
    c.addListener(_heard);
    // A font that comes after the first frame (the web loads Geist then) measures Rows and Columns again.
    PaintingBinding.instance.systemFonts.addListener(_fontsCame);
    if (widget.safariOnIphone) _askSafariSeen();
  }

  void _fontsCame() => setState(() {});

  /* The Safari banner comes up once the shelf says she has not dismissed it here. A setting that cannot be read leaves it
     up: the rule said again is the safe way to be wrong. */
  Future<void> _askSafariSeen() async {
    String? seen;
    try {
      seen = await c.shelf.setting(PhoneStudio.safariSeenKey);
    } on Object {
      seen = null;
    }
    if (mounted && seen == null) setState(() => _safari = true);
  }

  /* ✕: gone now, and remembered for this browser. */
  Future<void> _dismissSafari() async {
    setState(() => _safari = false);
    try {
      await c.shelf.setSetting(PhoneStudio.safariSeenKey, DateTime.now().toUtc().toIso8601String());
    } on Object {
      // Not remembered: the next visit says it again.
    }
  }

  @override
  void didUpdateWidget(PhoneStudio old) {
    super.didUpdateWidget(old);
    if (old.controller != c) {
      old.controller.removeListener(_heard);
      c.addListener(_heard);
      _notes = c.notes;
    }
  }

  @override
  void dispose() {
    c.removeListener(_heard);
    PaintingBinding.instance.systemFonts.removeListener(_fontsCame);
    HardwareKeyboard.instance.removeHandler(_escape);
    _menuFocus.dispose();
    super.dispose();
  }

  void _openMenu() {
    setState(() => _menu = true);
    HardwareKeyboard.instance.addHandler(_escape);
  }

  /* While the menu is open Escape shuts it, wherever focus is; while it is shut Escape is not handled here, so it
     reaches whatever else listens for it. */
  bool _escape(KeyEvent e) {
    if (!_menu || e.logicalKey != LogicalKeyboardKey.escape) return false;
    if (e is KeyDownEvent) _closeMenu();
    return true;
  }

  /* Shut at once; focus goes back to ≡, as the menu that held it has gone — unless `refocus` is false, when what was
     pressed in the top bar keeps it. */
  void _closeMenu({bool refocus = true}) {
    if (!_menu) return;
    HardwareKeyboard.instance.removeHandler(_escape);
    setState(() => _menu = false);
    if (refocus) _menuFocus.requestFocus();
  }

  /* Anything else in the top bar shuts the menu first, and keeps focus where it was pressed. */
  VoidCallback _shutThen(VoidCallback go) => () { _closeMenu(refocus: false); go(); };

  /* Each note the controller says, said again as a toast; the same words twice are two notes. That a short box cannot
     be arranged is not: the shortfall banner already says what to do. */
  void _heard() {
    if (c.notes == _notes) return;
    _notes = c.notes;
    if (c.note.isEmpty || (c.note == c.cantSolveWords && ShortfallBanner.shows(c))) return;
    widget.toaster.say(c.note);
  }

  /* With nothing on the board: a box short of 35 pieces is told so; while the board is being arranged Save waits; a
     full box that could not be arranged has its note said again. */
  Future<void> _save() async {
    if (c.busy) return;
    if (c.grid != null) {
      await c.save();
      return;
    }
    final b = c.box;
    if (b == null || c.piecesIn(b) < c.squares) {
      final words = L.of(context);
      return widget.toaster.say(c.onA4 ? words.canvasNothingToSave : words.canvasNothingToSaveSize('${c.squares}'));
    }
    if (c.solving) return;
    if (c.note.isNotEmpty) widget.toaster.say(c.note);
  }

  /* Free up space, from the Menu (his decision, 21 Oct): "Freeing space…" stands over the whole studio until the
     database has been written again, so nothing here is pressed or written meanwhile; then a toast says how much was
     freed. If it fails, the file is as it was (KanthaDatabase.freeSpace): the toast says nothing was lost, and the
     studio carries on. */
  Future<void> _freeSpace() async {
    final words = L.of(context), navigator = Navigator.of(context);
    unawaited(showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const FreeingSpace()));
    String said;
    try {
      final r = await c.shelf.db.freeSpace();
      said = words.deviceSpaceFreed(megabytes((r.before - r.after).clamp(0, r.before)), megabytes(r.after));
    } on Object catch (e, st) {
      reportError(e, st, 'while space was freed');
      said = words.deviceFreeSpaceFailed;
    }
    navigator.pop();
    widget.toaster.say(said);
  }

  /* Saved as it is first, then the Share sheet. */
  Future<void> _takeAway() async {
    final id = await c.takeAwayNow();
    if (id != null && mounted) widget.actions.openTakeAway(id);
  }

  /* The toasts belong to the studio under the menu: while the menu is open it covers them, and a screen reader does not
     hear them. */
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      // Tab goes through each part before the next, top to bottom: a square scrolled up under the top bar is still
      // the canvas's, after Share.
      builder: (context, _) => _menuKeys(FocusTraversalGroup(
        policy: _studioOrder,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : menuTurn,
              curve: Curves.fastOutSlowIn,
              color: _menu ? PhonePalette.canvas : PhonePalette.white,
              child: SafeArea(bottom: false, child: _topBar(context))),
          Expanded(child: Stack(fit: StackFit.expand, children: [
            // While the menu is open nothing under it is reached by a tap, Tab or a screen reader: focus stays in the
            // top bar and the menu.
            IgnorePointer(ignoring: _menu, child: ExcludeFocus(excluding: _menu,
                child: ExcludeSemantics(excluding: _menu, child: _studio(context)))),
            if (_menu)
              FocusTraversalOrder(order: const NumericFocusOrder(2),
                  child: FocusTraversalGroup(child: MenuPanel(actions: widget.actions, onClose: _closeMenu,
                      space: c.shelf.db.freesSpace ? c.shelf.db : null, onFreeSpace: _freeSpace))),
          ])),
        ]),
      )),
    );
  }

  /* While the menu is open Back shuts it (Escape: _escape). The same widgets either way, so nothing under them is built
     afresh. */
  Widget _menuKeys(Widget child) => PopScope(
        canPop: !_menu,
        onPopInvokedWithResult: (didPop, _) { if (!didPop) _closeMenu(); },
        child: child,
      );

  /* Under the top bar: the Safari banner, the canvas, and the dock — its panel over its tabs. The panel is its full
     height (dockPanelFor) unless the window is too short for it over the tabs with canvasLeast left for the board;
     then it gives way, to panelLeast, and scrolls. Shorter still, the whole of it scrolls. The toasts stand over the
     dock. */
  Widget _studio(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_safari) _safariBanner(context),
          Expanded(child: LayoutBuilder(builder: (context, room) {
            final line = boardSizeLine(context, room.maxWidth), bars = dockTabsHeight + inset;
            // The board's 120 px is its own: the shortfall banner, under it in the canvas, comes on top.
            final canvas = canvasLeast + (ShortfallBanner.shows(c) ? _shortfall : 0);
            final height = math.max(room.maxHeight, canvas + panelLeast + bars);
            final panel = math.min(dockPanelFor(line), height - bars - canvas);
            return ToastHost(
              toaster: widget.toaster,
              // Scrolled as a whole, the dock may be out of sight: the toast stands over the window's foot.
              bottom: (height > room.maxHeight ? 0 : panel + bars) + toastGap,
              child: SingleChildScrollView(key: const ValueKey('phone-under-banner'), child: SizedBox(height: height,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: FocusTraversalGroup(policy: _canvasOrder, child: _canvas())),
          FocusTraversalGroup(
            policy: _panelOrder,
            child: Container(
              key: const ValueKey('dock-panel'),
              height: panel,
              color: PhonePalette.white,
              foregroundDecoration: _edge(top: true),
              child: switch (_tab) {
                DockTab.patterns => DockPatterns(c: c, toaster: widget.toaster, line: line),
                DockTab.cloth => DockCloth(c: c, actions: widget.actions),
              },
            ),
          ),
          FocusTraversalGroup(
            policy: _tabsOrder,
            child: Container(
              key: const ValueKey('dock-tabs'),
              height: bars,
              padding: EdgeInsets.only(bottom: inset),
              color: PhonePalette.white,
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final t in DockTab.values) Expanded(child: _tabButton(context, t)),
              ]),
            ),
          ),
              ]))),
            );
          })),
        ]);
  }

  /* ≡, the KANTHA wordmark, then Open, Save and Share (owner, 23 December 2026). The wordmark takes the place the design's
     name had; Open opens My designs as the name did, and a screen reader still hears the name in Open's. */
  Widget _topBar(BuildContext context) {
    final words = L.of(context);
    final ready = c.grid != null && !c.busy;
    return Container(
      key: const ValueKey('phone-topbar'),
      height: 48,
      foregroundDecoration: _edge(),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ≡ first in Tab order, and the open menu's rows straight after it; then Open, Save and Share.
        FocusTraversalOrder(order: const NumericFocusOrder(1), child: Pressable(
          key: const ValueKey('phone-menu'),
          focusNode: _menuFocus,
          // Menu while ≡ shows, Close while × does.
          label: _menu ? words.canvasClose : words.canvasMenu,
          // Its name, under a mouse: the icon alone says nothing. Not while the menu is open: Close's title would
          // cover Help, the row under it.
          tooltip: _menu ? null : words.canvasMenu,
          expanded: _menu,
          excludeChildSemantics: true,
          onPressed: _menu ? _closeMenu : _openMenu,
          builder: (context, st) => focusRing(st.focused, SizedBox.square(dimension: 48,
              child: ColoredBox(color: st.hovered ? PhonePalette.hover : const Color(0x00000000),
                  child: Center(child: MenuIcon(open: _menu))))),
        )),
        // 146 px wide where there is room, as in the agreed mock-up; narrower on a narrow phone, 8 px clear of Open.
        Expanded(child: LayoutBuilder(builder: (context, room) => Align(alignment: Alignment.centerLeft,
            child: Wordmark(width: math.max(0, math.min(wordmarkWidth, room.maxWidth - 8)))))),
        FocusTraversalGroup(policy: _topOrder, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            _barButton(context, key: const ValueKey('phone-title'), word: words.canvasOpen,
                label: '${words.canvasOpen}, ${c.name}', icon: const tabler.FolderOpen(),
                onPressed: _shutThen(widget.actions.openDesigns)),
            KeyedSubtree(key: const ValueKey('phone-save'),
                child: _barButton(context, word: words.canvasSave, icon: const tabler.DeviceFloppy(), colour: PhonePalette.blue,
                    onPressed: _shutThen(_save))),
            KeyedSubtree(key: const ValueKey('phone-export'),
                child: _barButton(context, word: words.canvasShare, icon: const tabler.Share(), solid: true,
                    onPressed: ready ? _shutThen(_takeAway) : null)),
          ])),
      ]),
    );
  }

  /* Open, Save or Share: its 20 px icon over its word, 11/14 semi-bold, 48 wide and the bar's 48 tall (owner,
     23 December 2026). Share is solid blue and 52 wide; Open is in ink, Save in blue. Under large system text the word
     grows to barWordScaleMost and no more, so icon and word stay inside the bar, and a word too wide for the button is
     drawn smaller rather than cut. */
  Widget _barButton(BuildContext context, {Key? key, required String word, required tabler.Icon icon,
      required VoidCallback? onPressed, String? label, Color colour = PhonePalette.text, bool solid = false}) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: barWordScaleMost);
    return Pressable(
      key: key,
      label: label,
      excludeChildSemantics: label != null,
      onPressed: onPressed,
      builder: (context, st) {
        final (Color ground, Color ink) = switch (solid) {
          true when !st.enabled => (PhonePalette.disabled, PhonePalette.text2),
          true => (st.hovered ? PhonePalette.blueDark : PhonePalette.blue, PhonePalette.white),
          false => (st.hovered ? PhonePalette.hover : const Color(0x00000000), colour),
        };
        return focusRing(st.focused, Container(
          width: solid ? 52 : 48,
          decoration: BoxDecoration(color: ground),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            tablerIcon(icon, size: 20, color: ink),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(word, maxLines: 1, softWrap: false, textScaler: scaler,
                  style: pText(PType.barWord, color: ink))),
            ),
          ]),
        ));
      },
    );
  }

  /* Safari's 7-day rule across the whole width, on the blue tint with a 1 px line under it: the sentence at 13 on the
     left, wrapping, and ✕ on the right. Read as one region named by its sentence, with Close inside it. The canvas below
     loses its height, and the board is fitted again to what is left. */
  Widget _safariBanner(BuildContext context) {
    final words = L.of(context);
    return Semantics(
      container: true,
      liveRegion: false,
      label: words.deviceSafariBanner,
      child: Container(
        key: const ValueKey('safari-banner'),
        color: PhonePalette.tint,
        foregroundDecoration: _edge(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Expanded(child: ExcludeSemantics(child: Text(words.deviceSafariBanner, style: pText(PType.metadata)))),
          Pressable(
            key: const ValueKey('safari-banner-close'),
            label: words.canvasClose,
            excludeChildSemantics: true,
            onPressed: _dismissSafari,
            builder: (context, st) => focusRing(st.focused, SizedBox.square(dimension: 48,
                child: ColoredBox(color: st.hovered ? PhonePalette.hover : const Color(0x00000000),
                    child: Center(child: tablerIcon(const tabler.X(), size: 20))))),
          ),
        ]),
      ),
    );
  }

  /* Add a piece, for the box on the board when it is hers, else for a box her first photo makes. */
  void _addCloth() {
    final box = c.box;
    widget.actions.openCloth(box != null && c.mayEdit ? ClothOpen.add(box) : const ClothOpen.addToNew());
  }

  /* The board, centred while it fits and scrolled both ways when it does not. The fitted scale is worked out after the frame, for the room there is (applyFit). An unfilled box is 35
     dashed squares (decision 14), and the shortfall banner sits at the foot of the canvas, outside the scroll, 16 px in
     from each side; the board is fitted to the room above it, so no row of squares is under it. There is no start
     card (decision 15). */
  Widget _canvas() {
    if (ShortfallBanner.shows(c)) WidgetsBinding.instance.addPostFrameCallback((_) => _measureShortfall());
    return ColoredBox(
        key: const ValueKey('phone-canvas'),
        color: PhonePalette.canvas,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: Stack(fit: StackFit.expand, children: [
            LayoutBuilder(builder: (context, box) {
              final size = box.biggest, pad = canvasPadding(c.onA4);
              // The board's own room: the canvas less its padding and the 4 cm line.
              final room = Size(size.width - pad.horizontal, size.height - pad.vertical - (c.onA4 ? scaleLineRoom : 0));
              if (room != _pane) {
                _pane = room;
                WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) c.applyFit(room); });
              }
              return SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: size.width, minHeight: size.height),
                    child: Padding(
                      padding: pad,
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          if (c.onA4) const SizedBox(height: scaleLineRoom),
                          Board(key: const ValueKey('phone-board'), c: c, onEmptyCell: _addCloth),
                        ]),
                      ),
                    ),
                  ),
                ),
              );
            }),
            // Arranging, over the board as it stands: past a second, the ring and the words; past 10 s, the bar and Stop.
            if (c.solving && c.solveSince != null)
              Center(child: WaitNote(key: ObjectKey(c.solveSince), words: L.of(context).canvasSolving, step: c.solveStep,
                  stepWords: (done, of) => L.of(context).canvasSolvingStep('$done', '$of'),
                  onStop: c.canStop ? c.stopSolve : null, stopWords: L.of(context).canvasWaitStop)),
          ])),
          if (ShortfallBanner.shows(c))
            Padding(key: _shortfallKey, padding: const EdgeInsets.all(16),
                child: ShortfallBanner(c: c, onPressed: _addCloth)),
        ]),
      );
  }

  /* The shortfall banner's height as it was laid out, so the dock leaves the board its room over it. */
  void _measureShortfall() {
    final h = _shortfallKey.currentContext?.size?.height;
    if (mounted && h != null && h != _shortfall) setState(() => _shortfall = h);
  }

  /* Half the width each, with a 1 px line between them. The open tab is filled (owner, 23 December 2026, in place of
     the pill of 8 November): the pale accent, a 3 px blue line along its top, its icon and words blue in 600. The other
     has the dock's 1 px top edge, its words 500 in text2. Each tab draws its own top edge, so the blue line is not
     covered by the grey one. */
  Widget _tabButton(BuildContext context, DockTab t) {
    final words = L.of(context), on = _tab == t;
    final (name, icon) = switch (t) {
      DockTab.cloth => (words.canvasTabCloth, const tabler.Box() as tabler.Icon),
      DockTab.patterns => (words.canvasTabDesign, const tabler.LayoutGrid()),
    };
    final colour = on ? PhonePalette.blue : PhonePalette.text2;
    const edge = BorderSide(color: PhonePalette.border);
    return Pressable(
      key: ValueKey('tab-${t.name}'),
      selected: on,
      onPressed: () => setState(() => _tab = t),
      builder: (context, st) => focusRing(st.focused, Container(
        color: on ? PhonePalette.tint : st.hovered ? PhonePalette.hover : PhonePalette.white,
        foregroundDecoration: BoxDecoration(border: Border(
            top: on ? const BorderSide(color: PhonePalette.blue, width: tabLine) : edge,
            left: t == DockTab.values.first ? BorderSide.none : edge)),
        child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
          roleIcon(icon, PType.navigation, color: colour),
          const SizedBox(width: iconGap),
          Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: pText(PType.navigation, color: colour).copyWith(fontWeight: on ? FontWeight.w600 : null))),
        ])),
      )),
    );
  }
}

/* "Freeing space…" over the whole studio: no tap reaches past it, and Back and Escape do not close it. */
class FreeingSpace extends StatelessWidget {
  const FreeingSpace({super.key});

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: AlertDialog(
          key: const ValueKey('freeing-space'),
          content: Semantics(liveRegion: true, child: Row(children: [
            const WaitRing(size: 20),
            const SizedBox(width: 16),
            Flexible(child: Text(L.of(context).deviceFreeingSpace, style: pText(PType.bodySmall))),
          ])),
        ),
      );
}
