# The platform's sandboxed browser: the template preview recorder
# (`browse-the-template-gallery` D4, task 2.1, `record.mjs`) and the design
# render engine (`LagrangeBrowser.Render.Browser`, `render.mjs`).
#
# Built by `LagrangeBrowser.BrowserSandbox` the first time either needs it, tagged
# with the digest of this file and `template-recorder/`, so an edit to either
# makes a new tag and a rebuild follows.
#
#   docker build -f priv/Dockerfile -t axonn-template-recorder priv/template-recorder
#
# `node:24-slim` with only the browser Playwright needs (`sandbox/FR-255`),
# rather than the Playwright image, which carries Firefox and WebKit too.
# `playwright install --with-deps chromium` brings Chromium, its headless shell
# and their system libraries and fonts, at the version `package.json` pins.
# The full browser stays because `capture.mjs`'s headed path
# (`design/FR-274`) launches it. `webp` adds `cwebp` (the poster) and
# `img2webp` (the animated preview). `pwuser` is the user the Playwright image
# runs as, kept so the browser sandbox's uid rules hold.
#
# ⚠️ It runs under `--network none`. The recorder's document arrives with the
# vendored Tailwind build already inlined, so a template that needs the network
# for anything else (a web font) records with the fallback. The render engine's
# resources are prefetched by the platform and served from disk; a run's
# application is reached through the egress proxy pinned to it.
FROM node:24-slim

ENV PLAYWRIGHT_BROWSERS_PATH=/ms-playwright

RUN groupadd --gid 1001 pwuser \
 && useradd --uid 1001 --gid 1001 --create-home --shell /bin/bash pwuser

WORKDIR /opt/recorder
COPY package.json ./
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    --mount=type=cache,target=/root/.npm \
  rm -f /etc/apt/apt.conf.d/docker-clean \
 && apt-get update \
 && apt-get install -y --no-install-recommends webp \
 && npm install --omit=dev --no-audit --no-fund \
 && npx playwright install --with-deps chromium
COPY *.mjs ./

USER pwuser
