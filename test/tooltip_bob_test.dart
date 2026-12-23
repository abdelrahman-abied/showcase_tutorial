import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showcase_tutorial/showcase_tutorial.dart';
import 'package:showcase_tutorial/src/animated_transforms.dart';
import 'package:showcase_tutorial/src/sparse_ticker.dart';
import 'package:showcase_tutorial/src/tooltip_widget.dart';

const _frame = Duration(milliseconds: 16);

/// One sweep of the bob: the default 2 seconds in 16 ms frames, and the frame
/// after them, on which an [AnimationController] finds that its time is up.
const _sweep = 126;

/// Where the bob is, from 0 to 1, on the given frame when it is drawn on every
/// one, as it was up to 2.1.0.
double _everyFrame(int frame) {
  final sweep = min(frame % _sweep / (_sweep - 1), 1.0);
  return Curves.easeInOut.transform((frame ~/ _sweep).isEven ? sweep : 1 - sweep);
}

const _target = SizedBox(width: 48, height: 48, child: Text('target'));
const _long =
    'This is where your saved trips live. Tap any of them to see the plan, the tickets and the people with you.';

/// Opens a one-step tour around the showcase [step] builds, and stops on the
/// frame its tooltip first appears in, which is the one the bob starts on.
Future<ShowCaseWidgetState> _open(
  WidgetTester tester,
  Widget Function(GlobalKey key) step, {
  ValueNotifier<bool>? ticking,
}) async {
  final key = GlobalKey();
  final app = MaterialApp(
    home: ShowCaseWidget(
      builder: Builder(
        builder: (context) => Scaffold(body: Center(child: step(key))),
      ),
    ),
  );
  await tester.pumpWidget(
    ticking == null
        ? app
        : ValueListenableBuilder(
            valueListenable: ticking,
            builder: (context, enabled, child) => TickerMode(enabled: enabled, child: child!),
            child: app,
          ),
  );
  final state = ShowCaseWidget.of(tester.element(find.text('target')))..startShowCase([key]);
  for (var i = 0; i < 10 && find.byType(SlideTransitionBox).evaluate().isEmpty; i++) {
    await tester.pump(_frame);
  }
  return state;
}

/// The ends of the bob, as fractions of the tooltip's size.
typedef _Range = ({Offset begin, Offset end});
const _Range _below = (begin: Offset.zero, end: Offset(0, 0.1));
const _Range _above = (begin: Offset(0, -0.1), end: Offset(0, 0.1));
const _Range _left = (begin: Offset.zero, end: Offset(-0.06, 0));

/// How far the bob has moved the tooltip from where it rests, and how far a
/// whole sweep moves it, in physical pixels.
({double moved, double travel}) _bob(WidgetTester tester, [_Range range = _below]) {
  final box = tester.renderObject<RenderSlideTransitionBox>(find.byType(SlideTransitionBox));
  double pixels(Offset fraction) =>
      Offset(fraction.dx * box.size.width, fraction.dy * box.size.height).distance * tester.view.devicePixelRatio;
  return (moved: pixels(box.translation - range.begin), travel: pixels(range.end - range.begin));
}

void main() {
  group('the bob', () {
    for (final (name, range, step) in <(String, _Range, Widget Function(GlobalKey))>[
      ('below', _below, (key) => Showcase(key: key, title: 'T', description: 'Body', child: _target)),
      (
        'above, several lines',
        _above,
        (key) =>
            Showcase(key: key, title: 'T', description: _long, tooltipPosition: TooltipPosition.top, child: _target),
      ),
      (
        'beside',
        _left,
        (key) =>
            Showcase(key: key, title: 'T', description: 'Body', tooltipPosition: TooltipPosition.left, child: _target),
      ),
      (
        'custom widget',
        _below,
        (key) => Showcase.withWidget(key: key, height: 90, width: 120, container: const Text('Body'), child: _target),
      ),
      (
        'custom widget of unknown size',
        _below,
        (key) => Showcase.withWidget(key: key, container: const SizedBox(width: 90, height: 150), child: _target),
      ),
    ]) {
      for (final ratio in [1.0, 2.0, 3.0]) {
        testWidgets('keeps its path and timing: $name, ${ratio}x screen', (tester) async {
          tester.view
            ..devicePixelRatio = ratio
            ..physicalSize = Size(800, 600) * ratio;
          addTearDown(tester.view.reset);
          await _open(tester, step);

          // One physical pixel, or a third of a logical one if that is less.
          final limit = ratio < 3 ? ratio / 3 : 1.0;
          var drawn = 0;
          var last = 0.0;
          for (var frame = 1; frame <= _sweep * 5; frame++) {
            await tester.pump(_frame);
            final bob = _bob(tester, range);
            final exact = _everyFrame(frame) * bob.travel;
            final oneFrame = (exact - _everyFrame(frame - 1) * bob.travel).abs();
            expect(bob.moved, closeTo(exact, limit + 0.01), reason: 'frame $frame');
            if (bob.moved != last) drawn++;
            // No step is longer than the limit, unless a single frame's is.
            expect((bob.moved - last).abs(), lessThan(max(limit, oneFrame) + 0.01), reason: 'frame $frame');
            last = bob.moved;
          }
          // A pixel at a time takes at least this many...
          expect(drawn, greaterThan(_bob(tester, range).travel / limit * 5 * 0.9));
          // ...and fewer than there are.
          expect(drawn, lessThan(_sweep * 5 * 0.85));
        });
      }
    }

    testWidgets('of a short tooltip skips most frames', (tester) async {
      await _open(tester, (key) => Showcase(key: key, title: 'T', description: 'Body', child: _target));
      final places = <double>{};
      for (var frame = 0; frame < _sweep; frame++) {
        await tester.pump(_frame);
        places.add(_bob(tester).moved);
      }
      expect(places.length, lessThan(_sweep ~/ 2));
      // The tour is left open: the test fails if a timer outlives the tree.
    });

    testWidgets('stops with TickerMode and picks up again', (tester) async {
      final ticking = ValueNotifier(true);
      addTearDown(ticking.dispose);
      final state = await _open(
        tester,
        (key) => Showcase(key: key, title: 'T', description: 'Body', child: _target),
        ticking: ticking,
      );
      Future<int> places() async {
        final seen = <double>{};
        for (var frame = 0; frame < _sweep; frame++) {
          await tester.pump(_frame);
          seen.add(_bob(tester).moved);
        }
        return seen.length;
      }

      expect(await places(), greaterThan(10));
      ticking.value = false;
      await tester.pump(_frame);
      expect(await places(), 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
      ticking.value = true;
      await tester.pump(_frame);
      expect(await places(), greaterThan(10));
      state.dismiss();
      await tester.pumpAndSettle();
    });

    testWidgets('stops when the app moves to where TickerMode is off', (tester) async {
      final key = GlobalKey();
      final app = MaterialApp(
        key: GlobalKey(),
        home: ShowCaseWidget(
          builder: Scaffold(
            body: Center(
              child: Showcase(key: key, title: 'T', description: 'Body', child: _target),
            ),
          ),
        ),
      );
      Future<int> places() async {
        final seen = <double>{};
        for (var frame = 0; frame < _sweep; frame++) {
          await tester.pump(_frame);
          seen.add(_bob(tester).moved);
        }
        return seen.length;
      }

      await tester.pumpWidget(app);
      ShowCaseWidget.of(tester.element(find.text('target'))).startShowCase([key]);
      await tester.pump();
      await tester.pump();
      expect(await places(), greaterThan(10));
      await tester.pumpWidget(TickerMode(enabled: false, child: app));
      expect(await places(), 1);
      await tester.pumpWidget(app);
      expect(await places(), greaterThan(10));
    });

    testWidgets('starts when TickerMode comes on after the step opened', (tester) async {
      final ticking = ValueNotifier(false);
      addTearDown(ticking.dispose);
      await _open(
        tester,
        (key) => Showcase(key: key, title: 'T', description: 'Body', child: _target),
        ticking: ticking,
      );
      await tester.pump(const Duration(seconds: 3));
      ticking.value = true;
      final places = <double>{};
      for (var frame = 0; frame < _sweep; frame++) {
        await tester.pump(_frame);
        places.add(_bob(tester).moved);
      }
      expect(places.length, greaterThan(10));
    });

    testWidgets('leaves the tooltip in its place when a page covers the step and closes', (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          // A page within a page, as in an app with bottom tabs.
          home: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => ShowCaseWidget(
                builder: Scaffold(
                  body: Center(
                    child: Showcase(key: key, title: 'T', description: 'Body', child: _target),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> aSecond() async {
        for (var frame = 0; frame < 60; frame++) {
          await tester.pump(_frame);
        }
      }

      ShowCaseWidget.of(tester.element(find.text('target'))).startShowCase([key]);
      await aSecond();
      final box = find.byType(SlideTransitionBox);
      final place = tester.getTopLeft(box);
      navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('covers it'))));
      await aSecond();
      expect(box, findsNothing);
      navigator.currentState!.pop();
      await aSecond();
      expect(tester.getTopLeft(box), place);
    }, variant: TargetPlatformVariant.all());

    testWidgets('keeps its speed when movingAnimationDuration changes while it runs', (tester) async {
      final seconds = ValueNotifier(2);
      addTearDown(seconds.dispose);
      await _open(
        tester,
        (key) => ValueListenableBuilder(
          valueListenable: seconds,
          builder: (context, value, _) => Showcase(
            key: key,
            title: 'T',
            description: _long,
            movingAnimationDuration: Duration(seconds: value),
            child: _target,
          ),
        ),
      );
      for (var frame = 1; frame <= _sweep * 3; frame++) {
        if (frame == 40) seconds.value = 10;
        await tester.pump(_frame);
        final bob = _bob(tester);
        expect(bob.moved, closeTo(_everyFrame(frame) * bob.travel, 1.01), reason: 'frame $frame');
      }
    });

    testWidgets('follows a tooltip whose actions resize by themselves', (tester) async {
      final height = ValueNotifier(0.0);
      addTearDown(height.dispose);
      await _open(
        tester,
        (key) => Showcase(
          key: key,
          title: 'T',
          description: 'Body',
          actionsPosition: TooltipActionPosition.inside,
          actions: ValueListenableBuilder(
            valueListenable: height,
            builder: (context, value, _) => SizedBox(width: 40, height: value),
          ),
          child: _target,
        ),
      );
      final before = _bob(tester).travel;
      for (var frame = 1; frame <= _sweep; frame++) {
        // Mid-rest near the start, where a rest is longest.
        if (frame == 7) height.value = 200;
        await tester.pump(_frame);
        if (frame <= 7) continue;
        final bob = _bob(tester);
        expect(bob.travel, greaterThan(before * 1.5));
        expect(bob.moved, closeTo(_everyFrame(frame) * bob.travel, 1.01), reason: 'frame $frame');
      }
    });

    testWidgets('follows a change of pixel density without placing the tooltip again', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(800, 600);
      addTearDown(tester.view.reset);
      await _open(tester, (key) => Showcase(key: key, title: 'T', description: _long, child: _target));
      var rebuilds = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is ToolTipWidget) rebuilds++;
      };
      for (var frame = 1; frame <= _sweep; frame++) {
        if (frame == 20) {
          tester.view
            ..devicePixelRatio = 4
            ..physicalSize = const Size(800, 600) * 4;
        }
        await tester.pump(_frame);
        final bob = _bob(tester);
        expect(bob.moved, closeTo(_everyFrame(frame) * bob.travel, 1.01), reason: 'frame $frame');
      }
      debugOnRebuildDirtyWidget = null;
      expect(rebuilds, 0);
    });

    for (final noScale in [false, true]) {
      testWidgets('of no duration stays at its end, disableScaleAnimation: $noScale', (tester) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            home: ShowCaseWidget(
              disableScaleAnimation: noScale,
              builder: Scaffold(
                body: Showcase(
                  key: key,
                  title: 'T',
                  description: 'Body',
                  movingAnimationDuration: Duration.zero,
                  child: _target,
                ),
              ),
            ),
          ),
        );
        ShowCaseWidget.of(tester.element(find.text('target'))).startShowCase([key]);
        await tester.pump();
        for (var frame = 0; frame < 60; frame++) {
          await tester.pump(_frame);
          final bob = _bob(tester);
          expect(bob.moved, bob.travel);
        }
      });
    }

    testWidgets('follows a tooltip that grows while it is open', (tester) async {
      final text = ValueNotifier('Body');
      addTearDown(text.dispose);
      await _open(
        tester,
        (key) => ValueListenableBuilder(
          valueListenable: text,
          builder: (context, value, _) => Showcase(key: key, title: 'T', description: value, child: _target),
        ),
      );
      // Mid-rest near the start, where a rest is longest.
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(_frame);
      }
      final before = _bob(tester).travel;
      text.value = _long * 3;
      for (var frame = 7; frame <= _sweep; frame++) {
        await tester.pump(_frame);
        // The overlay is rebuilt a frame after the page is.
        if (frame < 10) continue;
        final bob = _bob(tester);
        expect(bob.travel, greaterThan(before * 1.5));
        expect(bob.moved, closeTo(_everyFrame(frame) * bob.travel, 1.01));
      }
    });
  });

  group('SparseTicker', () {
    testWidgets('ticks after its rest, with the time of the frame it ticks on', (tester) async {
      final ticks = <int>[];
      final ticker = SparseTicker(
        (elapsed) => ticks.add(elapsed.inMilliseconds),
        rest: () => const Duration(milliseconds: 40),
      )..start();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(ticks, [0, 40, 80]);
      ticker.dispose();
    });

    testWidgets('ticks on every frame when there is nothing to wait for', (tester) async {
      var ticks = 0;
      final ticker = SparseTicker((_) => ticks++, rest: () => const Duration(milliseconds: -5))..start();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(ticks, 10);
      ticker.dispose();
    });

    testWidgets('can be woken, muted, stopped and restarted while it sleeps', (tester) async {
      var ticks = 0;
      final ticker = SparseTicker((_) => ticks++, rest: () => const Duration(seconds: 10))..start();
      await tester.pump(_frame);
      expect(ticks, 1);

      ticker.wake();
      await tester.pump(_frame);
      expect(ticks, 2);

      ticker.muted = true;
      await tester.pump(const Duration(seconds: 20));
      expect(ticks, 2);
      ticker.wake(); // Not sleeping, so nothing to end.
      await tester.pump(_frame);
      expect(ticks, 2);
      ticker.muted = false;
      await tester.pump(_frame);
      expect(ticks, 3);

      ticker.stop();
      await tester.pump(const Duration(seconds: 20));
      expect(ticks, 3);
      ticker.start();
      await tester.pump(_frame);
      expect(ticks, 4);
      ticker.dispose();
    });

    testWidgets('sleeps longer when animations are slowed down', (tester) async {
      timeDilation = 5;
      addTearDown(() => timeDilation = 1);
      var ticks = 0;
      final ticker = SparseTicker((_) => ticks++, rest: () => const Duration(milliseconds: 100))..start();
      await tester.pump(_frame);
      await tester.pump(const Duration(milliseconds: 480));
      expect(ticks, 1);
      await tester.pump(const Duration(milliseconds: 40));
      expect(ticks, 2);
      ticker.dispose();
      timeDilation = 1;
    });
  });
}
