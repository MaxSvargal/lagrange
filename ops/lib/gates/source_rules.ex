defmodule Ops.Gates.SourceRules do
  @moduledoc """
  The rules about source text that tests once read the tree to check, run as
  one gate step (`testing/FR-026`). Each rule module's `rules/0` returns
  `%{name:, check:}` rows; `check` takes the repository root and returns
  `%{file:, line:, message:}` findings.
  """

  @root Path.expand("../../..", __DIR__)
  @lib "{apps,packages}/*/lib/**/*.ex"
  @seams Path.join(@root, "ops/seams.exs")
  @modules ~w(core web ash_way adapter_readers studio_timers telemetry consumption_rows owner_lookup outside_calls smoke_files journey_waits stage_kills test_hygiene platform_mechanics shell)
  @rules [
    Ops.Gates.SourceRules.Core,
    Ops.Gates.SourceRules.Web,
    Ops.Gates.SourceRules.AshWay,
    Ops.Gates.SourceRules.AdapterReaders,
    Ops.Gates.SourceRules.StudioTimers,
    Ops.Gates.SourceRules.Telemetry,
    Ops.Gates.SourceRules.ConsumptionRows,
    Ops.Gates.SourceRules.OwnerLookup,
    Ops.Gates.SourceRules.OutsideCalls,
    Ops.Gates.SourceRules.SmokeFiles,
    Ops.Gates.SourceRules.JourneyWaits,
    Ops.Gates.SourceRules.StageKills,
    Ops.Gates.SourceRules.TestHygiene,
    Ops.Gates.SourceRules.PlatformMechanics,
    Ops.Gates.SourceRules.Shell
  ]

  @doc "The glob of every app's and package's `lib/` modules."
  def lib, do: @lib

  @doc "The files the seam rule `name` permits, from `ops/seams.exs`."
  def seam(name) do
    {seams, _binding} = Code.eval_file(@seams)
    Map.fetch!(seams, name)
  end

  @doc "Loads the rule modules."
  def load do
    for name <- @modules, do: Code.ensure_loaded!(Module.concat(__MODULE__, Macro.camelize(name)))

    :ok
  end

  @doc "Every rule's findings over `root`, each carrying its rule's name."
  def findings(root \\ @root) do
    load()
    Gatehouse.SourceRules.findings(@rules, root, opts())
  end

  @doc "The rule named `name`'s findings over `root`."
  def findings(root, name) do
    load()
    Gatehouse.SourceRules.findings(@rules, root, name, opts())
  end

  @doc "Runs every rule over the repository (`testing/FR-059`)."
  def main(_argv) do
    load()
    Gatehouse.SourceRules.main(@rules, @root, opts())
  end

  defp opts, do: [exclude: [Ops.TestKitPaths.pattern()]]
end
