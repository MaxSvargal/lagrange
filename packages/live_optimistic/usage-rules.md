# live_optimistic usage rules

Draws a LiveView press at once and settles it on the server's reply. The server
stays the only owner of state; the browser holds in-flight presses only.

- Spread `LiveOptimistic.pick/4`, `flip/3`, `remove/3` or `submit/4` into the
  tag, and give the element a unique `id`. Add `shows/2` to a member that draws
  a group without pressing.
- Answer the press with `{:reply, %{ok: true}, socket}` or `%{ok: false}`. Add
  `value:` only when the server settled on something other than was sent.
- Answer `ok: true` when a removed item is already gone: the person wanted it
  gone, and putting it back would lie.
- Run client-only effects through `:exec`, and undo them through `:refused`.
- Do not write the hook's `data-optimistic-*` attributes by hand, and do not put
  a second `phx-hook` on the element.
- Do not use it for a press with no way to look done before the server answers;
  use LiveView's `phx-*-loading` classes for those.
