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
  @rules [
    Ops.Gates.SourceRules.Core,
    Ops.Gates.SourceRules.AshWay,
    Ops.Gates.SourceRules.Telemetry,
    Ops.Gates.SourceRules.OwnerLookup,
    Ops.Gates.SourceRules.OutsideCalls,
    Ops.Gates.SourceRules.StageKills,
    Ops.Gates.SourceRules.TestHygiene,
    Ops.Gates.SourceRules.PlatformMechanics,
    Gatehouse.SourceRules.Shell,
    Ops.Gates.SourceRules.HostPackage,
    Ops.Gates.ProductRules.Core,
    Ops.Gates.ProductRules.Web,
    Ops.Gates.ProductRules.AdapterReaders,
    Ops.Gates.ProductRules.StudioTimers,
    Ops.Gates.ProductRules.ConsumptionRows,
    Ops.Gates.ProductRules.SmokeFiles,
    Ops.Gates.ProductRules.JourneyWaits,
    Ops.Gates.ProductRules.FormRecovery,
    Ops.Gates.ProductRules.HostEnvironment
  ]

  @doc "The glob of every app's and package's `lib/` modules."
  def lib, do: @lib

  @doc "The files the seam rule `name` permits, from `ops/seams.exs`."
  def seam(name) do
    {seams, _binding} = Code.eval_file(@seams)
    Map.fetch!(seams, name)
  end

  @doc "The rule modules, the framework's here and the product's under `Ops.Gates.ProductRules`."
  def modules, do: @rules

  @doc "Loads the rule modules."
  def load do
    Enum.each(@rules, &Code.ensure_loaded!/1)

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
