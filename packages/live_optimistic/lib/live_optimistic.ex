defmodule LiveOptimistic do
  @moduledoc """
  Draws a LiveView press at once and settles it on the server's reply. Each
  helper returns attributes to spread on a tag that has
  an `id`, beside the control's own `phx-value-*` and `phx-target`:

      <button id={"row-" <> id} phx-value-id={id}
              data-selected={to_string(id == @current)}
              {LiveOptimistic.pick("select", "rows", id)}>

  The handler answers `{:reply, %{ok: true}, socket}`, `%{ok: true, value: v}`
  when it settled on something other than was sent, or `%{ok: false}`. Anything
  else puts the shown state back.

  Register the hook as `LiveOptimistic`:

      import {Hook as LiveOptimistic} from "live_optimistic"

  The pressing helpers share these options:

    * `:attribute` - the attribute drawn `"true"` or `"false"`, rendered by the
      control so the confirmed state can be read.
    * `:toggle` - a second press on the shown value clears it.
    * `:on` - the DOM event that presses, in place of the native binding. Give
      `on: "click"` to a container holding other controls, because a native
      `phx-click` would also answer a click on a child with no binding of its own.
    * `:exec` - a `Phoenix.LiveView.JS` command run at the press.
    * `:refused` - a `Phoenix.LiveView.JS` command run when the press does not
      stand: refused, unanswered at a reconnect, or declined while offline.
    * `:declined` - the id of a notice shown when pressed offline. Without it,
      the first element marked `data-optimistic-notice`.
    * `:offline` - `"decline"` declines a press made offline under a
      `data-optimistic-shell`, which otherwise queues it (`web-shell/FR-1959`).

  An element whose `data-optimistic-painted` lists events by space has a press
  of them that changes what is shown report how long it waited. Two frames after
  an accepted answer, the view gets `"interaction_painted"` with `event`, the
  `duration` in milliseconds, and `true` under the name of each element marked
  `data-optimistic-stand-in="name"` that had any opacity when the answer came. A
  press refused, or made or waited on while the page was hidden, reports nothing.
  """
  use Lagrange.Boundary, check: [in: false, out: false]

  @hook "LiveOptimistic"
  @shared [:attribute, :toggle, :on, :exec, :refused, :declined, :offline]

  @doc """
  One value of a group, shown on `:attribute` (default `data-selected`), or on
  `aria-current` with `current: true`.
  """
  def pick(event, group, value, opts \\ []) do
    opts = Keyword.validate!(opts, [:current | @shared])
    current = opts[:current]
    attribute = opts[:attribute] || if(!current, do: "data-selected")

    press(event, group, value, attribute, opts) ++ [{:"data-optimistic-current", current}]
  end

  @doc """
  A checkbox's `checked` state. `:state_key` adds the pressed state to the
  payload, because a rendered value is stale during a burst.
  """
  def flip(event, group, opts \\ []) do
    opts = Keyword.validate!(opts, [:state_key | @shared])

    press(event, group, "on", "checked", opts) ++
      [{:"data-optimistic-state-key", opts[:state_key]}]
  end

  @doc "A removal: `data-removed` is drawn `\"true\"`, which the product's CSS hides."
  def remove(event, group, opts \\ []) do
    opts = Keyword.validate!(opts, @shared)
    press(event, group, "removed", opts[:attribute] || "data-removed", opts)
  end

  @doc """
  A form's submit, pressing the value of the input named `input`, such as
  `"conversation[title]"`. The payload is the form's fields, nested as LiveView
  nests them.
  """
  def submit(event, group, input, opts \\ []) do
    opts = Keyword.validate!(opts, @shared)

    [
      {:"phx-submit", event},
      {:"data-optimistic-on", opts[:on] || "submit"},
      {:"data-optimistic-input", input}
      | member(event, group, nil, opts[:attribute], opts)
    ]
  end

  @doc """
  A member that presses nothing: `aria-busy` while the group is pending, the
  shown value as its text with `text: true`, or `:attribute` drawn `"true"` while
  the group shows `:value`.
  """
  def shows(group, opts \\ []) do
    opts = Keyword.validate!(opts, [:text, :value, :attribute])

    [
      {:"phx-hook", @hook},
      {:"data-optimistic-group", group},
      {:"data-optimistic-text", opts[:text]},
      {:"data-optimistic-value", opts[:value]},
      {:"data-optimistic-attribute", opts[:attribute]}
    ]
  end

  defp press(event, group, value, attribute, opts) do
    native =
      if(opts[:on], do: [{:"data-optimistic-on", opts[:on]}], else: [{:"phx-click", event}])

    native ++ member(event, group, value, attribute, opts)
  end

  defp member(event, group, value, attribute, opts) do
    [
      {:"phx-hook", @hook},
      {:"data-optimistic-group", group},
      {:"data-optimistic-event", event},
      {:"data-optimistic-value", value},
      {:"data-optimistic-attribute", attribute},
      {:"data-optimistic-toggle", opts[:toggle]},
      {:"data-optimistic-exec", opts[:exec]},
      {:"data-optimistic-refused", opts[:refused]},
      {:"data-optimistic-declined", opts[:declined]},
      {:"data-optimistic-offline", opts[:offline]}
    ]
  end
end
