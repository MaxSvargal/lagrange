defmodule Gatehouse.OpenSpec.ContractParseOnceTest do
  # guards: a contract's text is read as YAML once per process, so the roadmap
  # and the watch's rows, which parse each contract many times, answer in
  # seconds on a product with megabytes of contracts
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Contract

  @text """
  resources:
    - module: App.Ledger
  scenarios:
    - id: billing/FR-1/S1
      test: test/app/ledger_test.exs
      app: app
  """

  # Counts this process's calls of the YAML reader while `fun` runs.
  defp yaml_reads(fun) do
    :erlang.trace_pattern({YamlElixir, :read_from_string, :_}, true, [:global])
    :erlang.trace(self(), true, [:call])

    try do
      fun.()
    after
      :erlang.trace(self(), false, [:call])
    end

    count(0)
  end

  defp count(n) do
    receive do
      {:trace, _, :call, {YamlElixir, :read_from_string, _}} -> count(n + 1)
    after
      0 -> n
    end
  end

  test "the same text parses once, and a changed text parses again" do
    assert yaml_reads(fn ->
             {:ok, first} = Contract.parse(@text)
             assert Contract.parse(@text) == {:ok, first}
             assert Contract.yaml(@text) == {:ok, first.keys}
             assert {:ok, _} = Contract.parse(@text <> "\nproposed: true\n")
           end) == 2
  end

  test "a contract built from its parsed keys equals the parse, without reading YAML" do
    {:ok, parsed} = Contract.parse(@text)

    assert yaml_reads(fn -> assert Contract.from_keys(parsed.keys) == {:ok, parsed} end) == 0
    assert [%{app: "app", id: "billing/FR-1/S1"}] = parsed.scenarios
  end
end
