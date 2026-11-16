defmodule LagrangeWeb.Shell.Pane do
  @moduledoc """
  A module a product registers in its panes (`web-shell/FR-402`, `web-shell/FR-406`):
  `render/1` draws the artifact or ask, and the optional `label/1` gives the
  product's words for a transcript row the shell would otherwise word
  generically, or `nil`. The optional `notice/1` draws a run notice as the
  product's own row, or `nil` to leave it to the shell. `draw/2` wraps a pane's output, naming the module in
  dev and test; `missing/2` logs, once per key, a kind drawn generically.
  """
  @moduledoc tier: :extension
  use Phoenix.Component

  require Logger

  @callback render(map()) :: Phoenix.LiveView.Rendered.t()
  @callback label(key :: term()) :: String.t() | nil
  @callback notice(event :: map()) :: Phoenix.LiveView.Rendered.t() | nil

  @optional_callbacks label: 1, notice: 1

  @markers Application.compile_env(:lagrange_web_kit, :pane_markers, false)

  @doc "`module.render(assigns)`, inside a wrapper carrying `data-pane` when markers are on."
  @spec draw(module(), map()) :: Phoenix.LiveView.Rendered.t()
  if @markers do
    def draw(module, assigns), do: marked(%{pane: inspect(module), drawn: module.render(assigns)})

    attr :pane, :string, required: true
    attr :drawn, :any, required: true

    defp marked(assigns) do
      ~H"""
      <div data-pane={@pane} class="contents">{@drawn}</div>
      """
    end
  else
    def draw(module, assigns), do: module.render(assigns)
  end

  @doc """
  Logs that no pane is registered for the `what` `key`, once per node: the
  first call per key warns and later ones return `:ok`.
  """
  @spec missing(String.t(), term()) :: :ok
  def missing(_what, nil), do: :ok

  def missing(what, key) do
    seen = {__MODULE__, :missing, what, key}

    if :persistent_term.get(seen, false) do
      :ok
    else
      :persistent_term.put(seen, true)

      Logger.warning(
        "no pane is registered for the #{what} #{inspect(key)}; the shell draws its generic view"
      )
    end
  end
end
