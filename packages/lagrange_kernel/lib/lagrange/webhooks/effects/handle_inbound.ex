defmodule Lagrange.Webhooks.Effects.HandleInbound do
  @moduledoc "Hands a stored inbound event to its source's handler (`webhooks/FR-004`)."
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  alias Lagrange.Webhooks.Inbound
  alias Lagrange.Webhooks.InboundReceipt

  @doc false
  def key(%{source: source, key: key}), do: "#{source}:#{key}"

  @doc false
  def payload(%{id: id}), do: %{"id" => id}

  @impl true
  def run(%{"id" => id}, _context) do
    with {:ok, receipt} <- Ash.get(InboundReceipt, id, authorize?: false) do
      case Inbound.source(receipt.source) do
        nil -> {:error, "no inbound source #{receipt.source} is configured"}
        module -> receipt.payload |> module.normalize() |> module.handle()
      end
    end
  end
end
