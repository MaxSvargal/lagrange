defmodule Gatehouse.OpenSpec.AshVerify.Implicit.Ash do
  @moduledoc """
  The facts Ash itself adds: the primary key, the timestamps, the state
  machine attribute and the source attribute of each `belongs_to`
  (`verification/FR-1219`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.OpenSpec.AshVerify.Implicit

  @impl true
  def implicit(_resource, facts) do
    for {id, fact} <- facts,
        name = attribute(id |> String.split("/") |> List.last(), fact),
        do: "attribute:" <> name
  end

  defp attribute("attribute:" <> name, %{"primary_key" => true}), do: name

  defp attribute("attribute:" <> name, _fact) when name in ["inserted_at", "updated_at"],
    do: name

  defp attribute("state_machine", %{"attribute" => name}), do: name

  defp attribute("relationship:" <> _, %{"type" => "belongs_to", "source_attribute" => name}),
    do: name

  defp attribute(_id, _fact), do: nil
end
