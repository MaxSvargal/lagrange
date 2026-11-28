## 1. One request loop

- [x] 1.1 Write a test first in `packages/lagrange_hosting/test/lagrange/hosting/probe_links_served_test.exs`: a page at `/` that redirects to itself fails `links_served/2` with `"/ redirected more than 10 times"`. It is red because `fetch/3` reports a loop as `"/ never answered: \"/ redirected more than 10 times\""`. Then fold `fetch/3` into `hop/4`'s loop, which answers `{:ok, status, body}`, `{:left, status}`, `:looped` or `{:error, reason}` within a deadline, and call it from `serves/3`, `links_served/2` and `unserved/2`. Verify `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/probe_links_served_test.exs test/lagrange/hosting/sandbox_probe_test.exs test/lagrange/hosting/completion_redirect_test.exs`. {tokens: 35000}
  Fault-injection: ran; mapped `:looped` in `links_served/2` to a `never answered` error and the self-redirect case went red (5/6), then reverted.
  Decision: a 3xx with no `Location` now fails `links_served/2` as "answered 302", consistent with `serves/3` (accepted by review).
  Caught-by: `packages/lagrange_hosting/test/lagrange/hosting/probe_links_served_test.exs`.
- [x] 1.2 Write a test first in `packages/lagrange_hosting/test/lagrange/hosting/sandbox_probe_test.exs`: a stub route answers `200` and then sends a chunk every 100 ms without end, and `serves/3` with `deadline: 1_000` answers `:ok` within 2 seconds. It is red because the request reads the body whole and never returns. Then have the loop take a `:body` option: `:none` stops the response after its status, `:some` after the first chunk, and `{:max, bytes}` after that many bytes. `serves/3` asks `:none`, a linked asset `:some`, and the linking page `{:max, 2_000_000}`. Verify `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/sandbox_probe_test.exs test/lagrange/hosting/probe_links_served_test.exs`. {tokens: 35000}
  Fault-injection: ran; `serves/3` asked for `{:max, 1_000_000_000}` and the streaming case timed out and failed, then reverted.
  Caught-by: `packages/lagrange_hosting/test/lagrange/hosting/sandbox_probe_test.exs`.

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit ask-a-sandbox-through-one-redirect-loop --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
