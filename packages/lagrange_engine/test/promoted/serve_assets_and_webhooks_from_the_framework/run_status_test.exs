defmodule Lagrange.Promoted.ServeAssetsAndWebhooksFromTheFramework.RunStatusTest do
  @moduledoc """
  Promoted out of the archived change serve-assets-and-webhooks-from-the-framework.

  `agents/FR-493`: a product reads its project's status from the run through the engine.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Port.RunView
  alias Lagrange.Engine.RunStatus

  @tag subject: "Lagrange.Engine.RunStatus.derive/second-product-reads-status"
  test "a second product reads its project's status from the run" do
    assert RunStatus.derive({:ok, run(:admitted)}) == :queued

    assert RunStatus.derive(
             {:ok, [%{run: run(:completed), events: []}, %{run: run(:running), events: []}]}
           ) ==
             :in_progress

    assert RunStatus.derive({:ok, run(:expired)}) == :failed
    assert RunStatus.derive({:error, :timeout}) == :unknown
    assert RunStatus.derive({:ok, []}) == :unknown
  end

  defp run(state) do
    %RunView{
      id: Ecto.UUID.generate(),
      thread_id: Ecto.UUID.generate(),
      instruction: "second product",
      state: state,
      starting_stage: :render
    }
  end
end
