# on 2026-09-21, when the change was archived.

defmodule Promoted.AHostWithNoReachableToolchainRecordsItTest do
  @moduledoc """
  `{#model-access/FR-022/S4}` -- a host that offers the child no reachable
  toolchain records that, in the same place an unprovided guarantee is recorded,
  rather than leaving a run whose every tool call fails
  indistinguishable from one that had no tool calls to make.

  The two failure modes are recorded DIFFERENTLY on purpose, and the difference
  is asserted here: "this host has no toolchain" sends an operator to install
  one, "the toolchain this host points at is writable by the identity the child
  runs as" sends them to the ownership of a directory that already exists. A
  single note covering both would be a note that answers neither.

  ⚠️ The gap is driven through `unmet_guarantees/1`, which takes the resolver's
  answer rather than asking the host: a grader that only worked on a host with
  no toolchain would never run anywhere anyone could see it fail.
  """

  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Launch

  defp gap(answer) do
    answer
    |> Launch.unmet_guarantees()
    |> Keyword.get(:host_toolchain)
  end

  describe "a host with no reachable toolchain records it (`model-access/FR-022/S4`)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/absence-is-carried-as-unprovided"
    test "the absence is carried as an unprovided property with a note" do
      assert %{level: :not_provided, note: note} = gap({:error, :no_toolchain})
      assert note != ""
      assert note =~ "toolchain"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/host-that-has-one-is"
    test "a host that HAS one is not reported as lacking it" do
      refute gap({:ok, "/Library/Developer/CommandLineTools"})
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/level-is-one-recorded-set"
    test "the level is one the recorded set allows" do
      assert %{level: level} = gap({:error, :no_toolchain})
      assert level in [:self_reported, :not_provided]
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/gap-joins-guarantees-already-recorded"
    test "the gap joins the guarantees already recorded rather than replacing them" do
      with_toolchain = Launch.unmet_guarantees({:ok, "/Library/Developer/CommandLineTools"})
      without = Launch.unmet_guarantees({:error, :no_toolchain})

      assert Keyword.keys(with_toolchain) --
               Keyword.keys(without) == []

      assert :host_toolchain in Keyword.keys(without)
    end

    # The change's task 5.6: the two refusals must read differently.
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/refused-writable-toolchain-reads-differently"
    test "a refused writable toolchain reads differently from no toolchain at all" do
      %{note: writable} = gap({:error, {:writable, "/Applications/Xcode.app/Contents/Developer"}})
      %{note: absent} = gap({:error, :no_toolchain})

      refute writable == absent
      assert writable =~ "/Applications/Xcode.app/Contents/Developer"
      assert writable =~ "writable"
    end
  end
end
