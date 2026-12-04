defmodule Lagrange.Extension.PointCaseTest do
  use ExUnit.Case, async: true

  alias Lagrange.Extension

  defmodule Queues do
    @behaviour Lagrange.Extension
    @impl true
    def queues, do: [fixture: 2]
  end

  @tag subject: "platform/FR-267/a-registered-extension-s-queues-pass-the-contract-case"
  test "a registered extension's queues pass the queues point's contract case" do
    {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(Extension)

    [point] =
      for {{:callback, :queues, 0}, _, _, _, %{extension_point: point}} <- docs, do: point

    LagrangeTestKit.ExtensionPointCase.assert_contribution(
      point: point,
      contributor: {:extension, Queues},
      contribution: Extension.get(Queues, :queues),
      read: fn -> Enum.flat_map([Queues], &Extension.get(&1, :queues)) end
    )
  end
end
