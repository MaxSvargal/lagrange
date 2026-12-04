if Mix.env() == :test do
  defmodule Lagrange.Examples.Report do
    @moduledoc """
    Counts written and derived examples, `setup` escapes and `untested`
    reasons across companions (`verification/FR-011`, `verification/FR-013`).
    """
    use Boundary, top_level?: true, deps: [Lagrange.Resource.Verification]
    @moduledoc tier: :internal

    alias Lagrange.Examples.Info
    alias Lagrange.Resource.Verification

    @doc "`%{examples:, derived:, setup:, untested:}` over `companions`; `untested` counts their subjects' resources."
    @spec counts([module()]) :: %{
            examples: non_neg_integer(),
            derived: non_neg_integer(),
            setup: non_neg_integer(),
            untested: non_neg_integer()
          }
    def counts(companions) do
      {derived, examples} =
        companions
        |> Enum.flat_map(&Info.examples/1)
        |> Enum.split_with(&(Map.has_key?(&1, :derived) or Map.get(&1, :generated, false)))

      untested =
        for companion <- companions,
            {resource, _action} <- [Info.subject(companion)],
            Verification.Info.verified?(resource),
            entry <- Verification.Info.untested(resource),
            uniq: true,
            do: {resource, entry.action}

      %{
        examples: length(examples),
        derived: length(derived),
        setup: Enum.count(examples, & &1.setup?),
        untested: length(untested)
      }
    end
  end
end
