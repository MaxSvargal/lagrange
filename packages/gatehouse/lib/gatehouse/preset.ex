defmodule Gatehouse.Preset do
  @moduledoc "The steps a named gate preset gives each gate (`testing/FR-1132`)."
  @moduledoc tier: :public

  @product_precommit [
    :compile,
    :"deps.unlock",
    :format,
    :quarantine,
    :graph,
    :tier,
    :source_rules,
    :text,
    :readonly,
    :settings,
    :registries,
    :test_integrity,
    :deprecations,
    :doc_links,
    :shellcheck,
    :alias_check,
    :template_lock,
    :domain_boundaries,
    :ceilings,
    :retired_helpers,
    :upstream_pins
  ]
  @product_prepush [:connection, :sobelow, :"deps.audit", :"test.affected"]

  @doc """
  The steps the preset `name` gives `gate`. `:product`: precommit's steps
  and each extension's `steps(:precommit)` (`verification/FR-1046`),
  prepush's adding `connection`, `sobelow`, `deps.audit` and `test.affected`,
  and `openspec_check`'s the checks of each module of `extensions` that
  exports `checks/0`, such as `gatehouse_openspec`'s (`testing/FR-1132`).
  """
  @spec steps(:product, atom(), [module()]) ::
          [atom() | {String.t(), module()} | Gatehouse.Step.t()]
  def steps(name, gate, extensions \\ [])

  def steps(:product, :precommit, extensions),
    do: @product_precommit ++ extension_steps(extensions, :precommit)

  def steps(:product, :prepush, _extensions), do: @product_precommit ++ @product_prepush
  def steps(:product, :openspec_check, extensions), do: extension_checks(extensions)
  def steps(:product, _gate, _extensions), do: []

  def steps(name, _gate, _extensions),
    do: raise(ArgumentError, "gates: unknown preset #{inspect(name)}; the presets are [:product]")

  # verification/FR-1046: an extension that exports `steps/1` adds its own.
  defp extension_steps(extensions, gate) do
    for extension <- extensions,
        Code.ensure_loaded?(extension),
        function_exported?(extension, :steps, 1),
        step <- extension.steps(gate),
        do: step
  end

  defp extension_checks(extensions) do
    for extension <- extensions,
        Code.ensure_loaded?(extension),
        function_exported?(extension, :checks, 0),
        check <- extension.checks() do
      name =
        check
        |> Module.split()
        |> Enum.drop(2)
        |> Enum.map_join(".", &Macro.underscore/1)

      {name, check}
    end
  end
end
