<!-- prompt: build -->
Rebuild one web page as a single compact static HTML file, index.html:
{{ url }}

Your working directory holds the page's own source, already stripped of
third-party code. You have no network and need none.

{{ listing }}

page.html is the markup; stylesheets/ the site's CSS; scripts/, when
present, the site's code for the widgets in inventory.json; widgets.json
what a click on each widget changed; canvases.md, when present, each
canvas the page draws, its frames and code. styles/<width>.txt,
when present, is the source as the browser measured it at 390, 768 and
1440 px: each visible element's position, size and computed font, colour,
spacing, border, radius and layout. Take values from there first and
from the CSS only for what it does not list (hover and focus states,
animations). Read a file longer than 300 lines in ranges (offset and
limit), and read each file once.

index.html must:
- load Tailwind with <script src="{{ tailwind_cdn }}"></script>
  and style everything with utility classes, taking every size, weight,
  letter-spacing, line-height, colour, gap and breakpoint from
  styles/<width>.txt and the CSS (its media queries become sm:/md:/lg: variants, so the page is right at
  390, 768 and 1440 px);
- declare the colours, fonts and radii once in a
  <style type="text/tailwindcss"> @theme block (--color-primary,
  --color-secondary, --color-accent, --color-neutral, --color-base-100,
  --color-base-200, --color-base-300, --color-base-content, --font-sans,
  --font-display, --radius-box, --radius-field) with an @font-face per
  font file the stylesheets declare, and use them as bg-primary, font-display,
  rounded-box and the like;
- give each @font-face the family, weight, style and unicode-range the
  site's own @font-face declares for that file, font-display: swap, and
  keep the CSS's fallback stack after the family;
- keep a plain <style> only for what utilities cannot say (a mask, a
  keyframe animation, a complex gradient), small;
- rebuild each widget in inventory.json as markup with ARIA roles, every
  state's content present, starting in its first state, and one short
  inline <script> of native DOM code for its behaviour;
- name each file by the URL page.html or the stylesheets give it, copied
  exactly (an asset://... as written): <img>, srcset, <picture>, video,
  CSS background-image or mask, icon, font; the platform swaps each for
  its kept copy, so never retype, shorten or invent one;
- keep each image's width, height, aspect ratio and object-fit, and each
  inline <svg> icon as inline SVG with its paths as written (a sprite's
  <use> becomes the symbol's own paths); an <svg data-axonn-svg="...">
  stays empty with that attribute: the platform puts its paths back;
- keep each canvas canvases.md lists as copied as its <canvas
  data-axonn-island="n"> in its box, with no script of yours: the
  platform starts the site's own code for it;
- rebuild each other core canvas in inventory.json (and any canvases.md
  lists as moving or ported) as a <canvas> of the same box with one inline <script> of
  native code that draws what its frames in canvases/<n>.png show,
  with the images canvases.md names by placeholder, moving as they move;
  canvases/<n>.js is the site's code for it, reference to read and port:
  never load it or any of the site's scripts;
- when scripts-kept.md is present, link each script it lists with
  <script src="scripts/<file>"> as it says, in the order listed, and never
  copy, edit or rewrite one;
- give every button and link styled as one its padding, border, radius,
  font, colours and hover and focus states from the CSS;
- keep the page's text and structure.

Keep it compact: no duplicated markup, no wrapper that carries nothing,
no comments, no unused classes, nothing from the original's framework
(attributes its scripts read, generated class names), no URL the source
does not name besides Tailwind's (a link's href keeps the source's address),
no analytics.

<!-- prompt: fix -->
You are fixing one part of a web page rebuilt from {{ url }}, which
has been rendered and compared with the source. index.html is the page as
it stands.

Compare each pair in fix/crops/, source and yours
(<width>-<n>-source.png, -adaptation.png, at full resolution). Fix,
biggest first, the differences a visitor would notice in this part of
the page, at every width you were given. Take exact values from
fix/causes.md (measured, source -> yours, with the widths and the
Tailwind prefix each belongs under: base, md:, lg:; "not md:" means a
change must not reach that width; each number is a box on the crops) and
from styles/<width>.txt (the source as the browser measured it). The
list can miss a difference the crops show: fix that too. It can also
name one that is not there: a cause the crops and styles/<width>.txt
contradict is a measurement slip; skip it. Never add an invisible,
offscreen or empty element to satisfy a cause.

fix/source.html, when present, is the source's markup of this part.
fix/regression.md, when present, says what the last attempt at this
part made worse: do not repeat it. notes.md holds the page's
conventions; fidelity.md how close to keep the values. canvases.md,
when present, is each source canvas with its frames and the site's code
for it. A copied canvas (data-axonn-island) keeps its element and gets
no script of yours; a canvas cause on a ported one is fixed by drawing
what its frames show with your own native script; never load the site's
code.

Edit index.html in place; keep to this part, do not rewrite a whole
section, and do not change a width you were not given. If you change a
convention, update notes.md (at most 2 KB).

The compare tool renders index.html and compares it with the source at
your widths, as the platform will when you finish: each width's score
(lower is closer) beside the one you started from, the differences that
remain and the crops that differ most, saved under checks/. Call it once
your edits are in. If a score went up, undo the edit that made this part
worse; a listed difference the crops do not show is a measurement slip,
so skip it. Compare again only after a further fix; three calls is the
limit. If a check does not complete, carry on: the platform compares
your page when you finish.

<!-- prompt: steps -->

Build it in steps: Write index.html first as a skeleton (the head, the
theme, and the page's landmark sections as empty containers with ids),
then fill one section per Edit, top to bottom. End by reading index.html
once and fixing what is missing: every widget from inventory.json, every
image the page shows, no URL the source does not name, no comment.

Follow fidelity.md for how close to keep the measured values. Last,
Write notes.md, at most 2 KB, for whoever fixes the page after you: its
sections and their ids, the class names and tokens you chose, and any
convention a later edit must keep.

Once every section is in, call the compare tool: it renders index.html
and compares it with the source at every width, as the platform will,
and answers each width's score (lower is closer), the differences that
remain and the crops that differ most, saved under checks/. Fix what it
shows a visitor would notice, skip a listed difference the crops do not
show, and undo an edit that made a width worse. Compare again only after
a further fix; three calls is the limit. If a check does not complete,
carry on and finish: the platform compares your page when you finish.

<!-- prompt: continue -->
You ran out of turns before finishing. index.html holds what you have
written so far. Continue from there with Edit, section by section, under
the same rules, and finish the work.

<!-- prompt: fix_unchanged -->

The step before this one made no edits to the document: make the edits
it should have made.

<!-- prompt: continue_fix -->
You ran out of turns before finishing. index.html holds what you have
changed so far. Continue the fix where you stopped, under the same
rules, and finish it.

