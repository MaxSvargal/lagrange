defmodule LagrangeWeb.Shell.Viewers.Json do
  @moduledoc "The JSON viewer (`web-shell/FR-408`): a tree of `<details>`, open to the first level, past it above 1 MB."
  @moduledoc tier: :internal
  use Phoenix.Component

  alias LagrangeWeb.Shell.Type
  import LagrangeWeb.Shell.Viewers.Unreadable, only: [unreadable: 1]

  @large 1_000_000

  attr :artifact, :map, required: true

  def render(%{artifact: %{text: text}} = assigns) when is_binary(text) do
    case Jason.decode(text) do
      {:ok, tree} ->
        assigns =
          assign(assigns, tree: tree, open_depth: if(byte_size(text) > @large, do: 0, else: 1))

        ~H"""
        <div
          data-part="artifact"
          data-type={@artifact.type}
          data-artifact={@artifact.id}
          class={Type.at(:code)}
        >
          <.tree_node value={@tree} depth={0} open_depth={@open_depth} />
        </div>
        """

      {:error, _reason} ->
        unreadable(assigns)
    end
  end

  def render(assigns), do: unreadable(assigns)

  attr :key, :any, default: nil
  attr :value, :any, required: true
  attr :depth, :integer, required: true
  attr :open_depth, :integer, required: true

  defp tree_node(%{value: value} = assigns) when is_map(value) or is_list(value) do
    assigns = assign(assigns, :children, children(value))

    ~H"""
    <details open={@depth <= @open_depth} data-part="json-node">
      <summary>{@key}{summary(@value)}</summary>
      <div class="ml-ax-100">
        <.tree_node
          :for={{k, v} <- @children}
          key={k}
          value={v}
          depth={@depth + 1}
          open_depth={@open_depth}
        />
      </div>
    </details>
    """
  end

  defp tree_node(assigns) do
    ~H"""
    <div data-part="json-leaf"><span :if={@key}>{@key}: </span>{Jason.encode!(@value)}</div>
    """
  end

  defp children(map) when is_map(map), do: Enum.sort(map)
  defp children(list), do: Enum.with_index(list, fn v, i -> {i, v} end)

  defp summary(map) when is_map(map), do: " {#{map_size(map)}}"
  defp summary(list), do: " [#{length(list)}]"
end
