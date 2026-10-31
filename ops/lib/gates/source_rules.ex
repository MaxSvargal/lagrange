defmodule Ops.Gates.SourceRules do
  @moduledoc """
  The rules about source text that tests once read the tree to check, run as
  one gate step (`testing/FR-026`). Each rule module's `rules/0` returns
  `%{name:, check:}` rows; `check` takes the repository root and returns
  `%{file:, line:, message:}` findings.
  """

  @root Path.expand("../../..", __DIR__)
  @lib "packages/*/lib/**/*.ex"

  @doc "The glob of every package's `lib/` modules."
  def lib, do: @lib

  @doc "The files the seam rule `name` permits, from `ops/seams.exs`."
  def seam(name), do: Gatehouse.SourceRules.seam(Gatehouse.SourceRules.config(), name)

  @doc "The rule modules."
  def modules, do: section()[:modules]

  @doc "Loads the rule modules."
  def load do
    Enum.each(modules(), &Code.ensure_loaded!/1)

    :ok
  end

  @doc "Every rule's findings over `root`, each carrying its rule's name."
  def findings(root \\ @root) do
    load()
    Gatehouse.SourceRules.findings(modules(), root, opts())
  end

  @doc "The rule named `name`'s findings over `root`."
  def findings(root, name) do
    load()
    Gatehouse.SourceRules.findings(modules(), root, name, opts())
  end

  defp opts, do: [exclude: section()[:exclude], config_root: @root]

  defp section, do: Gatehouse.Config.section(:source_rules, @root)
end
