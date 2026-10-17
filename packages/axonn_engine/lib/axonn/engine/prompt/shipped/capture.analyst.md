<!-- prompt: analyze -->
You are looking at one page of a website, captured by a browser: {{ url }}

Your working directory holds the page's own source, already stripped of
third-party code. You have no network, and you need none.

- page.html: the page's markup after it settled.
- stylesheets/: the site's own stylesheets.
- widgets.json: every interactive widget the browser clicked, with the
  part of the markup the click changed, and the widgets it did not click.
- canvases.md, when present: each <canvas> the page draws, numbered,
  with its frames over a few seconds (canvases/<n>.png, left to right),
  the images it draws and the site's code that draws it
  (canvases/<n>.js, reference only).

Read a file longer than 300 lines in ranges (offset and limit), and read
each file once.

Write two files in the working directory, and nothing else.

meta.json, a JSON object proposing this page as a website template:
  "title": a short name for the template, not the company's name;
  "summary": one or two sentences on what kind of site it is and how it looks;
  "site_types": one to three of {{ site_types }};
  "industries": up to three of {{ industries }},
    or [] when none fits;
  "style_tags": one to five of {{ styles }}.

inventory.json, a JSON object {"widgets": [...]}, one entry per
interactive widget on the page (tabs, menus, dialogs, accordions,
carousels, disclosures, listboxes), each with:
  "kind": what it is, e.g. "tabs", "menu", "dialog", "accordion", "carousel";
  "selector": a CSS selector for it in page.html;
  "behaviour": in one sentence, what a click or key does and what changes.
Take the behaviour from widgets.json's before and after, not from guesses
about the site's code. A widget the browser did not click (its unclicked
list, or one page.html shows: a slider's arrows, a theme or language
switch) is listed too, its behaviour read from its markup. An empty list
is right for a page with none.

inventory.json also holds "canvases": [...], one entry per canvas in
canvases.md, each with:
  "n": its number in canvases.md;
  "role": what it shows, e.g. "hero image tiles", "footer particles";
  "core": true when it carries the design (a large or moving canvas a
    visitor sees first), false for a decoration;
  "behaviour": in one sentence, how it moves and what it draws, read
    from its frames and its code.
An empty list is right for a page with no canvas.

