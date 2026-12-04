## Context

A static site is a set of files at one commit. Hosting already has the
artifact model (immutable, pinned per environment, promoted and rolled
back), the reconciler that writes Caddy's routes, and a deploy worker
that walks phases. What is missing is a kind on the artifact, a deploy
path that skips the sandbox phases, and a file route.

Reuse record: `Artifact` and its pinning, the deploy worker's phase
walk, `Routing.CaddyReconciler`, Caddy's `file_server` as the loop host
already uses it. New: one attribute, one route kind, one atomic swap.

## Decisions

### D1 `kind` on the artifact, not a separate resource

`kind: :release | :files` with `:release` the default, and one
migration. Pinning, promotion and rollback stay one code path; the
deploy worker picks the phase list by kind (`:files`: store, swap,
smoke on files, reconcile). Alternative: a `StaticSite` resource
(rejected: promotion and rollback would be written twice).

### D2 One file root per environment, swapped by rename

Files are stored once per artifact under
`<data>/static/artifacts/<artifact_id>/`. The environment's root
`<data>/static/env/<environment_id>` is a symlink, replaced with
`rename(2)` of a new symlink. Caddy resolves the root per request, so a
request sees one artifact or the other. Alternative: copy into the
root (rejected: a request during the copy can mix two artifacts).

### D3 Cache by path shape

A path whose last segment carries a hex content hash of 8 or more
characters before its extension is immutable for a year; any other
path is `no-cache`, so a new deploy is seen at once while assets are
fetched once. Alternative: a manifest of hashed paths per artifact
(rejected: the shape is enough and needs no file).

### D4 Not-found

`try_files {path} {path}/index.html {path}.html` and, failing those,
`/404.html` with status 404 when the file set has it, else the edge's
own 404 page. A static hostname never routes to the catch-all, so no
request to it starts a sandbox.

## Risks

- A site whose asset names carry no hash is fetched each visit with
  `no-cache`; that is correct and only costs a 304.
- Disk grows with each artifact. The existing artifact retention counts
  `:files` artifacts the same way.

## Open questions

None. The cache rules follow the reading in Axonn's task 2.11.
