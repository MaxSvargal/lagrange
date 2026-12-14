defmodule Lagrange.Loop.Test.FakeKinds do
  @moduledoc """
  Harness kinds for the adapter contract's tests (`model-access/FR-075`):
  `Unguarded` meets every item but the product's guards and reports no
  usage; `Bare` declares nothing.
  """

  defmodule Unguarded do
    @moduledoc "A kind with every item but guards, and usage `:not_reported`."
    def kind, do: :codex_cli

    def contract,
      do: %{
        turn: "t",
        tools: "t",
        mcp: "m",
        guards: :none,
        limits: "l",
        usage: :not_reported,
        skill: "s"
      }

    def usage(_events), do: :not_reported
  end

  defmodule Bare do
    @moduledoc "A kind that declares nothing."
  end
end
