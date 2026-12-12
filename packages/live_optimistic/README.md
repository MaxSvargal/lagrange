# LiveOptimistic

Makes a Phoenix LiveView answer at once. A press is drawn in the frame it happens and settled on the server's reply. A visited location paints from a client cache while the live view loads. Offline, a visited location opens read-only and a press waits in an outbox. The server stays the only owner of state: the browser keeps rendered HTML and unsent presses, never records, and a refusal puts back what was shown. There is no JavaScript dependency.

```heex
<button id={"row-" <> id} phx-value-id={id}
        data-selected={to_string(id == @current)}
        {LiveOptimistic.pick("select", "rows", id)}>
```

```elixir
def handle_event("select", %{"id" => id}, socket) do
  case load(id) do
    {:ok, row} -> {:reply, %{ok: true}, assign(socket, current: row.id)}
    :error -> {:reply, %{ok: false, reason: "That row is gone"}, socket}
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

## The shell: cached locations and offline

Wrap the live main view in the root layout:

```heex
<p data-optimistic-offline-badge hidden>Offline: a saved copy</p>
<p data-optimistic-unsaved hidden>This page was not saved for offline use</p>
<p data-optimistic-refusal hidden>The server refused the change</p>
<div data-optimistic-shell
     data-optimistic-scope={@current_user && "#{@current_user.id}:#{@current_tenant}"}
     data-optimistic-build={Application.spec(:my_app, :vsn)}>
  {@inner_content}
</div>
```

- A live link is marked `aria-busy` at once. A location visited before paints its last snapshot in the same frame, inert, until the live view replaces it. Back and forward work the same way. Add `data-optimistic-prefetch` to the shell to fetch a hovered link's snapshot.
- Snapshots are kept in IndexedDB per scope (hashed in the browser) and build, 50 locations at most. A new scope, a new build, an empty scope (signed out) or a press on an element marked `data-optimistic-forget` wipes them, along with the stored shell and the cached assets.
- Mark what must never be stored with `data-optimistic-sensitive`. Passwords, CSRF tokens, scripts, ids and LiveView bindings are always stripped.
- Name the records a location shows with `data-optimistic-record="tenant:T:kind:id"`. When one changes, push the keys from the live view's PubSub handler:

  ```elixir
  def handle_info({:changed, keys}, socket),
    do: {:noreply, push_event(socket, "live_optimistic:invalidate", %{records: keys})}
  ```

- Offline, a navigation opens the stored shell and paints the location's snapshot with the badge, or shows the unsaved notice. Under a shell, a press made while disconnected is drawn pending (`data-optimistic-queued`) and replayed in press order on reconnect, carrying `optimistic_key` in its payload. Key the command with it so a replay takes effect once. A refused replay restores the drawing and shows the reply's `reason` in the refusal element. Give a control `offline: "decline"` to decline instead.

Serve the service worker from the endpoint, before the router:

```elixir
plug LiveOptimistic.ServiceWorker
```

The cache needs a secure context (https or localhost). Without the shell, the page behaves as before.

## Installing

The JavaScript ships in `assets/js`, the way `phoenix` ships its own. Put `deps` on esbuild's `NODE_PATH`, or alias the package, then register the hook and install the shell:

```js
import {Hook as LiveOptimistic, install} from "live_optimistic"

new LiveSocket("/live", Socket, {hooks: {LiveOptimistic}})
install()
```

`node bench/paint.mjs` measures press to first paint in Chromium (`CHROMIUM` names one); the package suite runs it with `LAGRANGE_BENCHMARK=1`.
