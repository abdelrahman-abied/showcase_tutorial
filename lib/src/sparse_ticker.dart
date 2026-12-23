/*

 * Copyright (c) 2026 Abdulrahman Mohamed
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be
 * included in all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A [Ticker] that sleeps through the frames in which nothing visibly moves.
///
/// A plain [Ticker] asks for a frame on every screen refresh for as long as it
/// runs, and each of those frames redraws the whole screen. The tooltip's bob
/// runs for as long as a step is open and moves a few pixels in two seconds, so
/// most of those frames look the same as the one before.
///
/// After each tick this one asks [rest] how long the next can wait. It only
/// decides *when* to tick: the time it reports is the frame's own, so the
/// animation it drives keeps its exact path, speed and turning points.
class SparseTicker extends Ticker {
  /// Creates a ticker that sleeps for [rest] between ticks.
  SparseTicker(super.onTick, {required this.rest, super.debugLabel});

  /// How long after the tick that just ran the next one is needed. Zero or less
  /// means on the next frame, as a plain [Ticker].
  final Duration Function() rest;

  Timer? _sleep;

  /// Ends the current sleep, if any, and ticks on the next frame.
  ///
  /// Call this when what [rest] was worked out from has changed.
  void wake() {
    if (_sleep == null) return;
    _sleep!.cancel();
    _sleep = null;
    super.scheduleTick();
  }

  // A sleeping ticker has its next tick arranged already, so starting, muting
  // and stopping it treat it like one that is waiting for a frame.
  @override
  bool get scheduled => _sleep != null || super.scheduled;

  @override
  void scheduleTick({bool rescheduling = false}) {
    final sleep = rescheduling ? rest() : Duration.zero;
    if (sleep <= Duration.zero) {
      super.scheduleTick(rescheduling: rescheduling);
    } else {
      _sleep = Timer(sleep * timeDilation, wake);
    }
  }

  @override
  void unscheduleTick() {
    _sleep?.cancel();
    _sleep = null;
    super.unscheduleTick();
  }
}

/// Vends the [SparseTicker] of a single [AnimationController].
///
/// Its owner calls [follow] from `initState` and `activate`, and [dispose]:
/// what [TickerProviderStateMixin] does by itself for its own tickers.
class SparseTickerProvider implements TickerProvider {
  /// Creates a provider whose ticker sleeps for [rest] between ticks.
  SparseTickerProvider(this.rest);

  /// See [SparseTicker.rest].
  final Duration Function() rest;

  /// The ticker, once the controller has asked for it.
  late final SparseTicker ticker;

  ValueListenable<TickerModeData>? _mode;

  @override
  Ticker createTicker(TickerCallback onTick) => ticker = SparseTicker(onTick, rest: rest);

  /// Makes the ticker obey the [TickerMode] around [context], now and whenever
  /// it changes.
  ///
  /// This listens to the mode instead of depending on it. A dependency would
  /// rebuild the widget on a change, which comes in the middle of a page
  /// transition: the tooltip would be placed by where its target is just then.
  void follow(BuildContext context) {
    final mode = TickerMode.getValuesNotifier(context);
    if (mode != _mode) {
      _mode?.removeListener(_obey);
      _mode = mode..addListener(_obey);
    }
    _obey();
  }

  void _obey() {
    final mode = _mode!.value;
    ticker
      ..muted = !mode.enabled
      ..forceFrames = mode.forceFrames;
  }

  /// Stops following the [TickerMode].
  void dispose() => _mode?.removeListener(_obey);
}

/// How long an animation at [value], on its way to [end], can go undrawn before
/// what it moves is more than [maxLag] from where it was last drawn.
///
/// [value] and [end] are positions in the animation, from 0 to 1, and
/// [duration] is the time from one to the other end of it. [maxLag] is a share
/// of the whole movement. [curve] must not turn back on itself.
///
/// The answer leaves time for the frame that ends the sleep to come up, so that
/// frame is drawn before the limit is passed rather than after. It can be
/// negative.
Duration restBeforeLag(
  double maxLag, {
  required double value,
  required double end,
  required Curve curve,
  required Duration duration,
}) {
  final drawnAt = curve.transform(value);
  bool within(double share) => (curve.transform(value + (end - value) * share) - drawnAt).abs() <= maxLag;

  // The share of the remaining time that passes before the limit is reached.
  var share = 1.0;
  if (!within(1)) {
    var tooLong = 1.0;
    share = 0;
    for (var i = 0; i < 12; i++) {
      final middle = (share + tooLong) / 2;
      within(middle) ? share = middle : tooLong = middle;
    }
  }
  return duration * ((end - value).abs() * share) - _wakeUp;
}

/// One refresh of a 60 Hz screen, and a little for the timer.
const _wakeUp = Duration(milliseconds: 20);
