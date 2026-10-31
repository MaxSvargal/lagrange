## Decisions

The design is axonn's `keep-idle-stop-across-proxy-reloads`, unchanged: skip an equal write, run the pass inside the write through `before_write:`, mark by a returned completer, count from zero after a mark, and carry the mark over a quiet pass.

### D1 — ids

Axonn's delta names `routing/FR-059`, which here is the seen-hostname sweep, so the requirement is `routing/FR-060`. `routing/FR-051` was never brought into this repo, so it is added whole.

### D2 — the pre-pass row starts `executing`

A row inserted `available` could be fetched by a queue while the caller runs it. A pass that fails deletes its row: its refusal is already logged, and `failed_since_last_pass?/0` would otherwise read a failure of routing's making as the sweep's.

### D3 — where the real-proxy facts are graded

This repo has no harness Caddy, and `:integration_caddy` runs only where a real admin socket exists, so `caddy_unchanged_write_test.exs` is probed and skipped here. Its round-trip claim and the reset were measured on a private `caddy:2-alpine` container, see tasks. No committed test sends traffic through a proxy; the product's routing lane can add the reset assertion beside `caddy_route_ordering_test.exs`.

### D4 — the reconciler guards the pass, the client does not

`before_write:` is a plain function to the client. Routing's refusal to wait on activity is the reconciler's rule, so the rescue sits there, around both the pass and its mark.
