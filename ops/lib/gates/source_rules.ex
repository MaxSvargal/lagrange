defmodule Ops.Gates.SourceRules do
  @moduledoc """
  The rules about source text that tests once read the tree to check, run as
  one gate step (`testing/FR-026`). Each rule module's `rules/0` returns
  `%{name:, check:}` rows; `check` takes the repository root and returns
  `%{file:, line:, message:}` findings.
  """

  @root Path.expand("../../..", __DIR__)
  @lib "packages/*/lib/**/*.ex"
  @rules [
    Ops.Gates.SourceRules.Core,
    Gatehouse.SourceRules.AshWay,
    Gatehouse.SourceRules.Telemetry,
    Gatehouse.SourceRules.OwnerLookup,
    Gatehouse.SourceRules.OutsideCalls,
    Gatehouse.SourceRules.StageKills,
    Gatehouse.SourceRules.TestHygiene,
    Gatehouse.SourceRules.Shell,
    Gatehouse.SourceRules.NewExports,
    Ops.Gates.SourceRules.HostPackage,
    Ops.Gates.SourceRules.OldNames,
    Ops.Gates.SourceRules.UsageRules
  ]

  @doc "The glob of every package's `lib/` modules."
  def lib, do: @lib

  @doc "The files the seam rule `name` permits, from `ops/seams.exs`."
  def seam(name), do: Gatehouse.SourceRules.seam(Gatehouse.SourceRules.config(), name)

  @doc "The rule modules."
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

  defp opts, do: [exclude: [Ops.TestKitPaths.pattern()], config_root: @root]
end
