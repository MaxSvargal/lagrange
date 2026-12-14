# live_optimistic usage rules

Draws a LiveView press at once and settles it on the server's reply, paints
visited locations from a client cache, and opens them offline. The server
stays the only owner of state; the browser keeps rendered HTML and unsent
presses only.

- Spread `LiveOptimistic.pick/4`, `flip/3`, `remove/3` or `submit/4` into the
  tag, and give the element a unique `id`. Add `shows/2` to a member that draws
  a group without pressing.
- Answer the press with `{:reply, %{ok: true}, socket}` or `%{ok: false}`. Add
  `value:` only when the server settled on something other than was sent, and
  `reason:` to tell the person why it was refused.
- Answer `ok: true` when a removed item is already gone: the person wanted it
  gone, and putting it back would lie.
- Run client-only effects through `:exec`, and undo them through `:refused`.
- Do not write the hook's `data-optimistic-*` attributes by hand, and do not put
  a second `phx-hook` on the element.
- Do not use it for a press with no way to look done before the server answers;
  use LiveView's `phx-*-loading` classes for those.
- Put `data-optimistic-shell` with `data-optimistic-scope` (user and tenant) and
  `data-optimistic-build` around `@inner_content` in the root layout, call
  `install()` beside the hook, and `plug LiveOptimistic.ServiceWorker` in the
  endpoint.
- Mark every field a person would not want left on a shared device
  `data-optimistic-sensitive`, such as an AshCloak attribute, and mark sign-out
  and tenant switch `data-optimistic-forget`.
- Mark the records a location shows `data-optimistic-record`, and push
  `live_optimistic:invalidate` with their keys from the live view that hears
  they changed.
- Key a command that a queued press can repeat with `params["optimistic_key"]`.
  Give `offline: "decline"` to a press that must not wait in the outbox.
