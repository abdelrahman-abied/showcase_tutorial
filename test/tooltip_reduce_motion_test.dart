import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showcase_tutorial/showcase_tutorial.dart';

const _frame = Duration(milliseconds: 16);

void _setFeatures(WidgetTester tester, {bool disableAnimations = false, bool reduceMotion = false}) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
    disableAnimations: disableAnimations,
    reduceMotion: reduceMotion,
  );
}

/// Opens a one-step tour and returns once the tooltip has finished scaling in.
Future<ShowCaseWidgetState> _open(
  WidgetTester tester, {
  bool? disableMovingAnimation,
  TooltipPosition? tooltipPosition,
  bool customWidget = false,
}) async {
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final key = GlobalKey();
  const target = SizedBox(width: 48, height: 48, child: Text('target'));
  await tester.pumpWidget(
    MaterialApp(
      home: ShowCaseWidget(
        builder: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: customWidget
                  ? Showcase.withWidget(
                      key: key,
                      height: 60,
                      width: 120,
                      disableMovingAnimation: disableMovingAnimation,
                      container: const Text('Body'),
                      child: target,
                    )
                  : Showcase(
                      key: key,
                      title: 'Title',
                      description: 'Body',
                      tooltipPosition: tooltipPosition,
                      disableMovingAnimation: disableMovingAnimation,
                      child: target,
                    ),
            ),
          ),
        ),
      ),
    ),
  );
  final state = ShowCaseWidget.of(tester.element(find.text('target')))..startShowCase([key]);
  await _pumpFor(tester, const Duration(milliseconds: 600));
  return state;
}

Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  for (var elapsed = Duration.zero; elapsed < duration; elapsed += _frame) {
    await tester.pump(_frame);
  }
}

Offset _tooltipAt(WidgetTester tester) => tester.getTopLeft(find.text('Body'));

/// How many times the tooltip changes direction, and how many distinct places
/// it is drawn at, over [duration].
Future<({int turns, int places})> _watch(WidgetTester tester, Duration duration) async {
  final places = <Offset>{_tooltipAt(tester)};
  var last = _tooltipAt(tester);
  var turns = 0;
  var direction = 0.0;
  for (var elapsed = Duration.zero; elapsed < duration; elapsed += _frame) {
    await tester.pump(_frame);
    final now = _tooltipAt(tester);
    places.add(now);
    final delta = now - last;
    final sign = (delta.dx + delta.dy).sign;
    if (sign != 0 && direction != 0 && sign != direction) turns++;
    if (sign != 0) direction = sign;
    last = now;
  }
  return (turns: turns, places: places.length);
}

Future<void> _close(WidgetTester tester, ShowCaseWidgetState state) async {
  state.dismiss();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the tooltip keeps moving when reduce motion is off', (tester) async {
    final state = await _open(tester);

    // Two seconds each way, for as long as the step is open.
    final seen = await _watch(tester, const Duration(seconds: 10));
    expect(seen.turns, 5);
    expect(seen.places, greaterThan(20));
    await _close(tester, state);
  });

  for (final (name, android) in [('Android remove animations', true), ('iOS reduce motion', false)]) {
    group(name, () {
      for (final (layout, position, custom) in [
        ('below or above', null, false),
        ('beside', TooltipPosition.right, false),
        ('custom widget', null, true),
      ]) {
        testWidgets('holds the tooltip still: $layout', (tester) async {
          final still = await _open(
            tester,
            disableMovingAnimation: true,
            tooltipPosition: position,
            customWidget: custom,
          );
          final rest = _tooltipAt(tester);
          await _close(tester, still);

          _setFeatures(tester, disableAnimations: android, reduceMotion: !android);
          final state = await _open(tester, tooltipPosition: position, customWidget: custom);
          expect(_tooltipAt(tester), rest);
          final seen = await _watch(tester, const Duration(seconds: 5));
          expect(seen.places, 1);
          await _close(tester, state);
        });
      }

      testWidgets('takes effect, and is undone, while a step is open', (tester) async {
        final state = await _open(tester);
        expect((await _watch(tester, const Duration(seconds: 1))).places, greaterThan(5));

        _setFeatures(tester, disableAnimations: android, reduceMotion: !android);
        await tester.pump();
        await tester.pump();
        expect((await _watch(tester, const Duration(seconds: 3))).places, 1);

        _setFeatures(tester);
        await tester.pump();
        expect((await _watch(tester, const Duration(seconds: 10))).turns, inInclusiveRange(4, 5));
        await _close(tester, state);
      });
    });
  }
}
