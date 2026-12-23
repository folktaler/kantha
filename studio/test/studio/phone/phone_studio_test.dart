import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantha_studio/studio/board.dart';
import 'package:kantha_studio/studio/phone/menu_panel.dart' show MenuIcon;
import 'package:kantha_studio/studio/phone/phone_studio.dart' show wordmarkWidth;
import 'package:kantha_studio/studio/phone/wordmark.dart';
import 'package:kantha_studio/studio/phone/phone_theme.dart';
import 'package:kantha_studio/studio/pressable.dart';
import 'package:kantha_studio/studio/studio_screen.dart';
import 'package:tabler_icons_next/tabler_icons_next.dart' as tabler;
import '../../support/fonts.dart';
import '../../support/pump.dart';
import '../../support/studio_fixture.dart';
import '../../support/targets.dart';


/* The phone studio (redesign handover, Screen: Studio): the top bar, the canvas, the dock panel and its tabs. */
final topbar = key('phone-topbar'), canvas = key('phone-canvas'), panel = key('dock-panel'), tabs = key('dock-tabs');
const savedFirst = 'Saved on this device. Back up from the menu to keep a copy.';
const nothingToSave = 'Add 35 pieces to your box before saving.';

/* The words inside a finder, and their style. */
TextStyle styleOf(WidgetTester tester, Finder inside, String words) =>
    tester.widget<Text>(find.descendant(of: inside, matching: find.text(words))).style!;

void main() {
  testWidgets('on a phone the top bar sits under the status inset, 48 tall: ≡, the wordmark, Open, Save, Share, left to right',
      (tester) async {
    tester.view.padding = const FakeViewPadding(top: 34, bottom: 14);
    tester.view.viewPadding = const FakeViewPadding(top: 34, bottom: 14);
    await tester.runAsync(loadFonts);
    final c = await pumpStudio(tester, size: phone);
    final bar = tester.getRect(topbar);
    expect((bar.top, bar.height), (34.0, 48.0));
    final menu = tester.getRect(key('phone-menu')), mark = tester.getRect(find.byType(Wordmark));
    final open = tester.getRect(key('phone-title'));
    final save = tester.getRect(key('phone-save')), export = tester.getRect(key('phone-export'));
    expect((menu.left, menu.width, menu.height), (0.0, 48.0, 48.0));
    expect(find.bySemanticsLabel('Menu'), findsOneWidget);
    expect(find.descendant(of: key('phone-menu'), matching: find.byType(MenuIcon)), findsOneWidget);
    expect(tester.widget<MenuIcon>(find.byType(MenuIcon)).open, isFalse, reason: '≡, not ×');
    // The wordmark straight after ≡, 146 wide at 390 (owner's mock-up, 23 December 2026), centred down the bar.
    expect((mark.left, mark.width), (menu.right, wordmarkWidth));
    expect(mark.height, closeTo(146 * 8 / 53, 0.01));
    expect(mark.center.dy, closeTo(bar.center.dy, 0.5));
    expect(open.left, greaterThanOrEqualTo(mark.right + 8 - 0.5));
    expect(save.left, closeTo(open.right, 0.5));
    expect(export.left, closeTo(save.right, 0.5));
    expect(export.right, closeTo(phone.width, 0.5));
    for (final (name, r, width) in [('Open', open, 48.0), ('Save', save, 48.0), ('Share', export, 52.0)]) {
      expect((r.top, r.height, r.width), (bar.top, 48.0, width), reason: name);
    }

    // The wordmark is a header named Kantha, not a button; the design's name is no longer shown, but is read in Open's
    // name. Open still opens My designs (the title's key).
    final handle = tester.ensureSemantics();
    final heard = tester.getSemantics(find.byType(Wordmark)).getSemanticsData();
    expect((heard.label, heard.flagsCollection.isHeader, heard.flagsCollection.isButton), ('Kantha', true, false));
    expect(tester.widget<Pressable>(key('phone-title')).label, 'Open, ${c.name}');
    expect(find.descendant(of: topbar, matching: find.text(c.name)), findsNothing);
    handle.dispose();
    expect(find.byType(TextField), findsNothing);

    // Each: its 20 px icon over its word, 11/14 semi-bold. Open in ink, Save in blue, Share white on blue.
    for (final (k, word, icon, colour) in [
      ('phone-title', 'Open', tabler.FolderOpen, PhonePalette.text),
      ('phone-save', 'Save', tabler.DeviceFloppy, PhonePalette.blue),
      ('phone-export', 'Share', tabler.Share, PhonePalette.white),
    ]) {
      final s = styleOf(tester, key(k), word);
      expect((s.fontFamily, s.fontSize, s.fontWeight, s.height! * s.fontSize!, s.color), ('Geist', 11.0, FontWeight.w600, 14.0, colour),
          reason: word);
      final i = tester.getRect(find.descendant(of: key(k), matching: find.byType(icon)));
      expect(i.size, const Size(20, 20), reason: word);
      expect(i.bottom, lessThan(tester.getRect(find.descendant(of: key(k), matching: find.text(word))).top + 0.5), reason: word);
    }
    final ground = find.descendant(of: key('phone-export'), matching: find.byWidgetPredicate((w) =>
        w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).color == PhonePalette.blue));
    expect(ground, findsOneWidget);

    // The canvas between the bar and the dock; the dock panel 232 over the tabs (Rows and Columns on one line, in the
    // studio's own faces), 48 and the home indicator.
    final area = tester.getRect(canvas), dock = tester.getRect(panel), foot = tester.getRect(tabs);
    expect(area.top, closeTo(bar.bottom, 0.5));
    expect(area.bottom, closeTo(dock.top, 0.5));
    expect(tester.widget<ColoredBox>(canvas).color, PhonePalette.canvas);
    expect(dock.height, 232.0);
    expect(foot.top, closeTo(dock.bottom, 0.5));
    expect((foot.height, foot.bottom), (48.0 + 14, phone.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a narrow phone the wordmark shrinks to keep 8 px clear of Open; at 360 and up it is 146 wide', (tester) async {
    for (final (width, mark) in [(320.0, 320.0 - 48 - 148 - 8), (360.0, wordmarkWidth), (390.0, wordmarkWidth)]) {
      await pumpStudio(tester, size: Size(width, 700));
      final r = tester.getRect(find.byType(Wordmark));
      expect(r.width, closeTo(mark, 0.01), reason: '$width');
      expect(r.right, lessThanOrEqualTo(tester.getRect(key('phone-title')).left - 8 + 0.5), reason: '$width');
      expect(tester.takeException(), isNull, reason: '$width');
    }
  });

  testWidgets('under large system text (1.0, 1.3, 2.0) Open, Save and Share keep their words inside the 48 px bar', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(loadFonts);
    for (final scale in [1.0, 1.3, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final size in [phone, const Size(320, 700)]) {
        await pumpStudio(tester, size: size);
        expect(tester.takeException(), isNull, reason: '$scale at ${size.width}: nothing overflows');
        final bar = tester.getRect(topbar);
        expect(bar.height, 48.0);
        for (final (k, word) in [('phone-title', 'Open'), ('phone-save', 'Save'), ('phone-export', 'Share')]) {
          final button = tester.getRect(key(k)), words = tester.getRect(find.descendant(of: key(k), matching: find.text(word)));
          expect(button.contains(words.topLeft) && button.contains(words.bottomRight - const Offset(0.01, 0.01)), isTrue,
              reason: '$scale at ${size.width}: "$word" $words inside $button');
        }
      }
    }
  });

  testWidgets('on a phone the dock tabs are a half each, a 1 px line between; Design is open, and a tap on Cloth box opens it',
      (tester) async {
    await pumpStudio(tester, size: phone);
    expect(key('tab-finish'), findsNothing, reason: 'no Preview tab (his pick, 8 November 2026)');
    for (final t in ['tab-cloth', 'tab-patterns']) {
      final r = tester.getRect(key(t));
      expect((r.width, r.height), (phone.width / 2, 48.0), reason: t);
    }
    // The open tab is filled (owner, 23 December 2026): the pale accent, a 3 px blue line along its top, blue words in
    // 600. The other: white, the dock's 1 px top edge, words 500 in text2. Cloth box, on the right of nothing, has no
    // line on its left; Design has the 1 px line between them.
    void selected(String tab, String words) {
      for (final (t, w) in [('tab-cloth', 'Cloth box'), ('tab-patterns', 'Design')]) {
        final on = t == tab, s = styleOf(tester, key(t), w);
        expect((s.fontSize, s.fontWeight, s.color),
            (14.83, on ? FontWeight.w600 : FontWeight.w500, on ? PhonePalette.blue : PhonePalette.text2),
            reason: '$w when $words is selected');
        expect(tester.widget<Pressable>(key(t)).selected, on, reason: '$w: a screen reader hears it selected');
        final box = tester.widget<Container>(find.descendant(of: key(t), matching: find.byType(Container)).first);
        expect(box.color, on ? PhonePalette.tint : PhonePalette.white, reason: '$w: its ground');
        final edge = (box.foregroundDecoration! as BoxDecoration).border! as Border;
        expect((edge.top.color, edge.top.width), on ? (PhonePalette.blue, 3.0) : (PhonePalette.border, 1.0), reason: '$w: its top');
        expect((edge.left.color, edge.left.width), t == 'tab-cloth' ? (BorderSide.none.color, 0.0) : (PhonePalette.border, 1.0),
            reason: '$w: the line between');
      }
    }
    selected('tab-patterns', 'Design');
    await tester.tap(key('tab-cloth'));
    await tester.pumpAndSettle();
    selected('tab-cloth', 'Cloth box');
  });

  for (final (what, sample) in [('her Box 1', false), ('the Sample box', true)]) {
    testWidgets('on a phone, on $what, the board fits the canvas, across its width; every button at least 44 px', (tester) async {
      sample ? await pumpOnSample(tester, size: phone) : await pumpStudio(tester, size: phone);
      final board = tester.getRect(find.byType(Board)), area = tester.getRect(canvas);
      expect(area.contains(board.topLeft) && area.contains(board.bottomRight), isTrue, reason: '$board in $area');
      expect(board.width, lessThanOrEqualTo(phone.width - 32));
      expect(checkTargets(tester, 44), greaterThanOrEqualTo(7));
    });
  }

  // Moved from layout_test.dart's "every control" loop: the phone's own screens.
  testWidgets('on a phone every control is at least 44 px: the studio, the Menu, My designs with a design\'s ⋯ sheet open', (tester) async {
    await pumpStudio(tester, size: phone);
    expect(checkTargets(tester, 44), greaterThanOrEqualTo(7), reason: 'the studio');
    await tester.tap(key('phone-menu'));
    await tester.pumpAndSettle();
    expect(checkTargets(tester, 44), greaterThanOrEqualTo(3), reason: 'the Menu');
    await tester.tap(key('phone-menu'));
    await tester.pumpAndSettle();
    await tester.tap(key('phone-save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.tap(key('phone-title'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    expect(checkTargets(tester, 44), greaterThan(5), reason: 'My designs');
  });

  testWidgets('on a phone a long name is read in Open\'s name, and nothing in the bar overflows', (tester) async {
    final c = await pumpStudio(tester, size: phone);
    c.setName('Marigold and indigo with a border of madder red');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.widget<Pressable>(key('phone-title')).label, 'Open, Marigold and indigo with a border of madder red');
    expect(tester.getRect(key('phone-title')).width, 48.0);
  });

  testWidgets('on a phone the first Save toasts where things are kept', (tester) async {
    await pumpStudio(tester, size: phone);
    await tester.tap(key('phone-save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text(savedFirst), findsOneWidget);
    expect(find.descendant(of: key('phone-toast'), matching: find.text(savedFirst)), findsOneWidget);
  });

  // On an empty box: a box of 10 pieces is still arranged today (the test solver deals any pieces it is given).
  testWidgets('on a phone Save on an empty box toasts that there is nothing to save, then the toast goes', (tester) async {
    final c = await pumpStudio(tester, size: phone);
    late int made;
    await tester.runAsync(() async {
      made = await c.shelf.makeBox();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    c.openBox(made);
    await tester.pumpAndSettle();
    expect(c.grid, isNull);
    await tester.tap(key('phone-save'));
    await tester.pump();
    expect(find.text(nothingToSave), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2800));
    expect(find.text(nothingToSave), findsNothing);
  });

  // Review fix 1: no grid is not the same as fewer than 35 pieces.
  testWidgets('on a phone, on a full box, Save while the board is being arranged says nothing and saves nothing', (tester) async {
    final c = await pumpStudio(tester, size: phone);
    c.grid = null;
    c.solving = true;
    await tester.tap(key('phone-save'));
    await tester.pump();
    expect(find.text(nothingToSave), findsNothing);
    expect(key('phone-toast'), findsNothing);
    expect(c.busy, isFalse, reason: 'no save was started');
  });

  testWidgets('on a phone, on a full box that could not be arranged, Save says why again, not that it needs 35 pieces', (tester) async {
    final c = await pumpStudio(tester, size: phone);
    c.grid = null;
    c.solving = false;
    c.note = 'This pattern could not be made from this box.';
    await tester.tap(key('phone-save'));
    await tester.pump();
    expect(find.text(nothingToSave), findsNothing);
    expect(find.descendant(of: key('phone-toast'), matching: find.text('This pattern could not be made from this box.')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2800));
  });

  testWidgets('on a phone, on a box of 10 pieces with nothing on the board, Save says it needs 35 pieces', (tester) async {
    final c = await pumpStudio(tester, size: phone);
    await tester.runAsync(() => c.shelf.addClothForTest(boxPieces: 10));
    await tester.pumpAndSettle();
    c.grid = null;
    c.solving = false;
    await tester.tap(key('phone-save'));
    await tester.pump();
    expect(find.text(nothingToSave), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2800));
  });

  testWidgets('on a phone what the studio says is a toast, and the same words said again are a new one', (tester) async {
    final c = await pumpStudio(tester, size: phone);
    c.note = 'The cloth could not be read.';
    // ignore: invalid_use_of_protected_member
    c.notifyListeners();
    await tester.pump();
    expect(find.descendant(of: key('phone-toast'), matching: find.text('The cloth could not be read.')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2800));
    expect(find.text('The cloth could not be read.'), findsNothing);
    c.note = 'The cloth could not be read.';
    // ignore: invalid_use_of_protected_member
    c.notifyListeners();
    await tester.pump();
    expect(find.text('The cloth could not be read.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2800));
  });

  // 548: an iPhone SE's window in Safari, its bars showing. The dock's panel is 232 tall (owner, 21 Oct; Rows and Columns,
  // 31 Oct 2026), so the board would need squares under 24 px, the owner's floor (31 Oct 2026): it stays at 6 px a cm.
  testWidgets('on a short phone (390 × 548) the board stays at 6 px a cm, its squares 24 px, and the canvas scrolls to it',
      (tester) async {
    await tester.runAsync(loadFonts);
    final c = await pumpStudio(tester, size: const Size(390, 548));
    expect(tester.takeException(), isNull);
    expect(c.ppc, 6);
    final scroll = find.descendant(of: canvas, matching: find.byType(Scrollable)).first;
    expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, greaterThan(0));
  });

  testWidgets('on a phone too short to fit the board (390 × 440) the canvas scrolls to the whole of it', (tester) async {
    await pumpStudio(tester, size: const Size(390, 440));
    expect(tester.takeException(), isNull);
    expect(find.byType(Board), findsOneWidget);
    final scroll = find.descendant(of: canvas, matching: find.byType(Scrollable)).first;
    expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, greaterThan(0));
    expect(tester.getRect(find.byType(Board)).bottom, greaterThan(tester.getRect(canvas).bottom));
  });

  // One screen at every width (2026-10-11 one-screen spec, decision 1).
  testWidgets('a phone that turns wide keeps the one screen, widened to its 600 px column, on the same controller', (tester) async {
    final c = await pumpStudio(tester, size: phone);
    tester.view.physicalSize = tablet;
    await tester.pumpAndSettle();
    expect(topbar, findsOneWidget);
    expect(tester.getRect(topbar).width, 600);
    expect(tester.widget<StudioScreen>(find.byType(StudioScreen)).controller, same(c));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tablet turned to a phone and back is fitted to the tablet again', (tester) async {
    final c = await pumpStudio(tester, size: tablet);
    final desk = c.ppc;
    tester.view.physicalSize = phone;
    await tester.pumpAndSettle();
    expect(c.ppc, isNot(desk), reason: 'fitted to the phone');
    tester.view.physicalSize = tablet;
    await tester.pumpAndSettle();
    expect(c.ppc, desk);
  });

  testWidgets('on a phone ≡ opens the Menu: Help, Privacy policy, Shop and Back up, with their notes', (tester) async {
    await pumpStudio(tester, size: phone);
    await tester.tap(key('phone-menu'));
    await tester.pumpAndSettle();
    for (final w in ['Back to site', 'Help', 'Privacy policy', 'Shop', 'catsofkochi shop', 'Back up or move to another device',
        'Your work is kept on this device only']) {
      expect(find.text(w), findsOneWidget, reason: w);
    }
    checkTargets(tester, 44);
  });

  testWidgets('on a phone Back to site opens the home page, Help the help page, Privacy policy the policy, Shop the shop, '
      'and the title My designs', (tester) async {
    final went = Went();
    await pumpWith(tester, went, size: phone);
    for (final row in ['Back to site', 'Help', 'Privacy policy', 'Shop']) {
      await tester.tap(key('phone-menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(find.text('catsofkochi shop'), findsNothing, reason: 'the sheet closed');
    }
    await tester.tap(key('phone-title'));
    await tester.pumpAndSettle();
    expect(went.log, ['link https://kantha.app/', 'link https://kantha.app/help', 'link https://kantha.app/policies/privacy',
        'link https://catsofkochi.com/shop/', 'designs']);
  });

  testWidgets('a tablet turned to a short phone toasts the first thing the studio says after it turns', (tester) async {
    final c = await pumpStudio(tester, size: tablet);
    // A phone too short to fit the board, so fitting it says nothing: the note is the first thing the phone hears.
    tester.view.physicalSize = const Size(390, 300);
    await tester.pumpAndSettle();
    expect(topbar, findsOneWidget);
    c.note = 'The cloth could not be read.';
    // ignore: invalid_use_of_protected_member
    c.notifyListeners();
    await tester.pump();
    expect(find.descendant(of: key('phone-toast'), matching: find.text('The cloth could not be read.')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2800));
  });

  for (final (what, sample) in [('her Box 1', false), ('the Sample box', true)]) {
    testWidgets('on a phone, on $what, the 4 cm line is the only thing over the board, inside the canvas', (tester) async {
      sample ? await pumpOnSample(tester, size: phone) : await pumpStudio(tester, size: phone);
      expect(key('pattern-description'), findsNothing, reason: 'no description line (owner, 19 Oct)');
      final line = tester.getRect(find.descendant(of: find.byType(Board), matching: find.text('4 cm')));
      final area = tester.getRect(canvas);
      expect(line.top, greaterThanOrEqualTo(area.top + 24), reason: '$line under the canvas\'s 24 px');
    });
  }

  testWidgets('on a phone with a 34 px home indicator the toast stands 14 px over the dock', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    final c = await pumpStudio(tester, size: phone);
    c.note = 'The cloth could not be read.';
    // ignore: invalid_use_of_protected_member
    c.notifyListeners();
    await tester.pump();
    final toast = tester.getRect(key('phone-toast')), dock = tester.getRect(panel);
    expect(phone.height - toast.bottom, 232.0 + 48 + 34 + 14);
    expect(dock.top - toast.bottom, 14.0);
    await tester.pump(const Duration(milliseconds: 2800));
  });
}
