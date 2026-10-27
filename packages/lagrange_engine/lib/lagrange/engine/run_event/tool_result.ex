defmodule Lagrange.Engine.RunEvent.ToolResult do
  @moduledoc """
  `RunEvent :tool_result`: a settled call's whole result, from the row or from
  the object it was offloaded to (`agents/FR-433`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Store

  @impl true
  def run(input, _opts, context) do
    with {:ok, event} <- Ash.get(RunEvent, input.arguments.event_id, read_opts(context)) do
      whole(event.payload)
    end
  end

  # `Ash.Context.to_opts/2` alone drops `:tenant_id`, and the read policy needs
  # it; pass `source_context` through whole.
  defp read_opts(context) do
    Ash.Context.to_opts(context, context: context.source_context)
  end

  defp whole(%{"result_ref" => key} = payload) when is_binary(key) do
    with {:ok, %{body: bytes}} <- Store.get(key) do
      decoded(bytes, payload["result_encoding"])
    end
  end

  defp whole(payload), do: {:ok, payload["result"]}

  defp decoded(bytes, "json"), do: Jason.decode(bytes)
  defp decoded(bytes, _text), do: {:ok, bytes}
end
