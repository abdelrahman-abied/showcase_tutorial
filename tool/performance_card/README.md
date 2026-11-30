# Performance card

Source of `preview/performance.gif`, the animated card in the README's
Performance section. Maintainer-only: `tool/` and the GIF are left out of the
published package (see `.pubignore`), and the README loads the GIF from GitHub.

- `card.html` draws the card. `window.render(t)` paints the frame at `t`
  seconds (0–6), so each frame is deterministic.
- `render_frames.js` screenshots one PNG per frame with Playwright.
- `render.sh` runs both steps and encodes the GIF with ffmpeg and gifsicle.

```sh
npm i playwright-core   # once, anywhere on NODE_PATH
tool/performance_card/render.sh
```

## Where the numbers come from

- **Rebuilds** (tour start 100 → 51, step change 121 → 48, 0 while a step
  animates, was 1): the widget-test benchmark, recorded in
  [`benchmark/RESULTS.md`](../../benchmark/RESULTS.md) under "After 2.0.0:
  animations at paint time".
- **Frame-time strip:** drawn from an approximation of the spread measured on
  the phone during the 2.1.0 release check (Infinix X687, Android 10, profile
  mode, the device harness in `benchmark/`, a 30-step tour of 1,091 frames:
  total p50 7.3 ms, p90 9.3 ms, p99 10.8 ms, 1 frame over 16 ms). That run
  isn't in `RESULTS.md`; the knots are in `card.html`.
- **Tap to tooltip** is two frames at 60 fps (about 33 ms).

If a release changes any of these, update `card.html` and run `render.sh`.
