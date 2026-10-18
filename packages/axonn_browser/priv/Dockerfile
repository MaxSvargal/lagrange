# The platform's sandboxed browser: the template preview recorder
# (`browse-the-template-gallery` D4, task 2.1, `record.mjs`) and the design
# render engine (`AxonnBrowser.Render.Browser`, `render.mjs`).
#
# Built by `AxonnBrowser.BrowserSandbox` the first time either needs it, tagged
# with the digest of this file and `template-recorder/`, so an edit to either
# makes a new tag and a rebuild follows.
#
#   docker build -f priv/Dockerfile -t axonn-template-recorder priv/template-recorder
#
# The Playwright image carries Node, Chromium and its system libraries at the
# version `apps/axonn_web/assets/package.json` pins. `webp` adds `cwebp` (the
# poster) and `img2webp` (the animated preview).
#
# ⚠️ It runs under `--network none`. The recorder's document arrives with the
# vendored Tailwind build already inlined, so a template that needs the network
# for anything else (a web font) records with the fallback. The render engine's
# resources are prefetched by the platform and served from disk.
FROM mcr.microsoft.com/playwright:v1.63.0-noble

RUN apt-get update \
 && apt-get install -y --no-install-recommends webp \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/recorder
COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund
COPY *.mjs ./
RUN chmod -R a+rX /opt/recorder

USER pwuser
