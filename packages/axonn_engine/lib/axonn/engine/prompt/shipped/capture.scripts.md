<!-- prompt: analyze -->
You are looking at the scripts of one page of a website, captured by a
browser: {{ url }}

Your working directory holds an index of the page's scripts, not the scripts.
You have no network, and you need none.

- scripts.md: the script files in units. A unit is the files one runtime
  loads (a framework's chunks, one bundle and what it loads); each is
  headed by its id in backticks, with its files, sizes, what loaded them,
  labels, and the canvases it draws. A file marked floor is dropped by the
  platform whatever you say; do not argue with it.
- film/run.png: the page scrolled from top to bottom with its scripts
  running, one viewport after another, left to right.
- film/bare.png: the same offsets with JavaScript off.
- dependence.json: how far the two films differ (0 the same, 1 entirely
  different) and the offsets where they differ most.
- page.html: the page's markup after it settled.
- canvases.md, when present: each canvas, its frames and the code around the
  place that draws it (canvases/<n>.js, reference only).

Decide which units drive the page's design: what a visitor sees as it
scrolls and moves (a scroll-driven hero, a pinned section, an entrance
animation, a canvas, the code that hydrates the page's markup). Keep a unit
when the films differ where it acts, or when the page cannot work without
it. Drop a unit that only measures, tracks, advertises, chats or asks for
consent, and one whose absence the films do not show. A unit is kept or
dropped as a whole.

Read each file once. Write one file in the working directory, and nothing
else.

scripts.json, a JSON object:
  "units": one entry per unit in scripts.md, each
    {"id": "u1", "verdict": "keep" or "drop", "why": one sentence};
  "canvases": one entry per canvas in canvases.md, each
    {"n": its number, "copy": true when its drawing script is a unit you
    keep and it stands alone, else false, "unit": the unit that draws it,
    "why": one sentence}.
An empty "canvases" list is right for a page with no canvas.
