// node --test packages/lagrange_browser/priv/template-recorder/application.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { CONSOLE_CHARS, line, plan } from "./application.mjs";

const shot = (extra) => ({ route: "/", width: 390, height: 844, scroll: 0, reduced_motion: false, name: "root-phone.png", ...extra });

test("each scroll position of one route, width and motion is a shot of one page load", () => {
  const { port, loads } = plan({
    port: 4000,
    shots: [
      shot({ name: "root-w390-s0.png" }),
      shot({ name: "root-w390-s50.png", scroll: 0.5 }),
      shot({ route: "/menu", width: 1440, height: 900, name: "menu-desktop.png" }),
    ],
  });

  assert.equal(port, 4000);
  assert.deepEqual(
    loads.map((load) => [load.route, load.width, load.shots.map((s) => [s.name, s.scroll])]),
    [
      ["/", 390, [["root-w390-s0.png", 0], ["root-w390-s50.png", 0.5]]],
      ["/menu", 1440, [["menu-desktop.png", 0]]],
    ],
  );
});

test("a shot that could name a file or a page outside the application is dropped", () => {
  const { loads } = plan({
    port: 4000,
    shots: [
      shot({ name: "../escape.png" }),
      shot({ name: "root.png/../../x.png" }),
      shot({ route: "//other-host/" }),
      shot({ route: "http://example.com/" }),
      shot({ width: 99999 }),
      shot({ name: "kept.png" }),
    ],
  });

  assert.deepEqual(loads.flatMap((load) => load.shots.map((s) => s.name)), ["kept.png"]);
});

test("a port that is not one is no port", () => {
  assert.equal(plan({ port: "4000", shots: [] }).port, null);
  assert.equal(plan({ port: 70000, shots: [] }).port, null);
});

test("a scroll position is clamped and a missing one is the top", () => {
  const { loads } = plan({ port: 4000, shots: [shot({ scroll: 7, name: "a.png" }), shot({ scroll: undefined, name: "b.png" })] });
  assert.deepEqual(loads[0].shots.map((s) => s.scroll), [1, 0]);
});

test("a console line is capped", () => {
  assert.equal(line("x".repeat(1000)).length, CONSOLE_CHARS);
});
