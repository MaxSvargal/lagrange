# Observability

## Declare objectives on the resource

```elixir
observability do
  slo(:invite, p95: 500, success: 0.99)
  funnel(:collaboration, step: :invited, on: :invite)
  edit_of_run(:revise, run: :run_id, size: :changed_lines)
end
```

- `slo` names an action and its latency percentiles (ms) and success ratio.
- `funnel` writes one row to `config :lagrange_resource, :funnel_store` when
  the action commits, in its transaction. With no store configured the
  step is skipped.
- `edit_of_run` names the attributes holding the run id and the edit's
  size.
- Each names an action of this resource; an unknown action fails the build.
- Every create, update and destroy reports its `tenant_id` to the open span
  on its own. Do not add that change yourself.

## Spans

- Build span metadata with `Lagrange.Resource.Span.metadata/1`. It keeps only
  the known keys (`Lagrange.Resource.Span.keys/0`); never put a person's
  content in a span.
- Wrap work in `Lagrange.Resource.Span.span/4` to emit start, stop and
  exception events with an outcome.

## Live views fold notifications

```elixir
feed = Lagrange.Resource.Feed.new(rows, keep: &(&1.state != :archived))

def handle_info(notification, socket) do
  feed = Lagrange.Resource.Feed.absorb(socket.assigns.feed, notification)
  {:noreply, assign(socket, feed: feed, rows: Lagrange.Resource.Feed.rows(feed))}
end
```

- A live view keeps a resource's rows by folding its PubSub notifications
  with `Lagrange.Resource.Feed`, not by reading again on every message.
- A notification older than the held row, by `version:` (default
  `:updated_at`), changes nothing. A row `keep` rejects is dropped.
