# LiveOptimistic

Draws a Phoenix LiveView press at once and settles it on the server's reply. The server stays the only owner of state: the browser holds in-flight presses only, and a refusal puts back what was shown. There is no client store, no sync engine and no JavaScript dependency.

```heex
<button id={"row-" <> id} phx-value-id={id}
        data-selected={to_string(id == @current)}
        {LiveOptimistic.pick("select", "rows", id)}>
```

```elixir
def handle_event("select", %{"id" => id}, socket) do
  case load(id) do
    {:ok, row} -> {:reply, %{ok: true}, assign(socket, current: row.id)}
    :error -> {:reply, %{ok: false}, socket}
  end
end
```

A control stays a native LiveView control, so `LiveViewTest` drives it and it still presses without the hook.

| Helper | Draws |
|---|---|
| `pick/4` | One value of a group |
| `flip/3` | A checkbox |
| `remove/3` | A row leaving, through `data-removed` |
| `submit/4` | A form's input value |
| `shows/2` | A member that presses nothing: text or `aria-busy` |

## Installing

The JavaScript ships in `assets/js`, the way `phoenix` ships its own. Put `deps` on esbuild's `NODE_PATH`, or alias the package, and register the hook:

```js
import {Hook as LiveOptimistic} from "live_optimistic"

new LiveSocket("/live", Socket, {hooks: {LiveOptimistic}})
```
