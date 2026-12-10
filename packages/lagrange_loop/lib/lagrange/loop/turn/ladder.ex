defmodule Lagrange.Loop.Turn.Ladder do
  @moduledoc """
  The escalation ladder of `coding-loop/FR-2181`: `loop: [ladder:]` maps a
  tier to `{AFTER, NEXT}`, AFTER failed checks on that tier before the task
  moves to NEXT, a tier, or `:restart`, the restart of `coding-loop/FR-004`
  after the `repairs:` setting's repairs when AFTER is `:repairs`. The count
  comes from the event log per task and tier, so a loop restart keeps it; no
  model name is compared. `gate:` sends a red gate command's task to
  `standard` at once (`coding-loop/FR-2158`).
  """
  @moduledoc tier: :internal

  @defaults [
    gate: {1, :standard},
    mechanical: {2, :standard},
    standard: {2, :deep},
    deep: {:repairs, :restart}
  ]

  @doc "The default ladder."
  @spec defaults() :: keyword()
  def defaults, do: @defaults

  @doc """
  The tier a task that starts on `tier` runs at under `config`'s ladder, with
  `failed` its failed checks per tier name: one rung up for each tier whose
  count reached its AFTER. A tier the ladder does not name stays.
  """
  @spec next(keyword(), String.t() | nil, %{optional(String.t()) => non_neg_integer()}) ::
          String.t() | nil
  def next(config, tier, failed), do: climb(ladder(config), tier, failed, [])

  @doc "Whether a task on `tier` can climb under `config`'s ladder: its rung leads to a tier."
  @spec climbs?(keyword(), String.t() | nil) :: boolean()
  def climbs?(config, tier) when is_binary(tier),
    do: match?({n, up} when is_integer(n) and up != :restart, rung(ladder(config), tier))

  def climbs?(_config, _tier), do: false

  defp climb(_ladder, nil, _failed, _seen), do: nil

  defp climb(ladder, tier, failed, seen) do
    with {after_n, up} when is_integer(after_n) and up != :restart <- rung(ladder, tier),
         false <- tier in seen,
         true <- Map.get(failed, tier, 0) >= after_n do
      climb(ladder, Atom.to_string(up), failed, [tier | seen])
    else
      _ -> tier
    end
  end

  defp rung(ladder, tier) do
    Enum.find_value(ladder, fn {name, rung} -> if Atom.to_string(name) == tier, do: rung end)
  end

  defp ladder(config), do: config[:ladder] || @defaults

  @doc """
  The ladder `given` over the defaults, checked against the tier table
  `tiers`: every tier it names and every NEXT tier must have an entry, an
  AFTER is a positive integer or `:repairs`, and no rung leads back to a tier
  it left. Raises `ArgumentError` naming the tiers.
  """
  @spec check!(keyword() | nil, keyword()) :: keyword()
  def check!(given, tiers) do
    ladder = Keyword.merge(@defaults, given || [])

    for {tier, rung} <- ladder do
      case rung do
        {after_n, up} when (is_integer(after_n) and after_n > 0) or after_n == :repairs ->
          known!(tier, tiers)
          if up != :restart, do: known!(up, tiers)

        other ->
          raise ArgumentError,
                "loop: [ladder: [#{tier}: #{inspect(other)}]] is not {AFTER, NEXT}, " <>
                  "AFTER a positive integer or :repairs and NEXT a tier or :restart"
      end
    end

    Enum.each(Keyword.keys(ladder), &acyclic!(ladder, &1, []))
    ladder
  end

  defp known!(tier, tiers) do
    unless is_atom(tier) and Keyword.has_key?(tiers, tier),
      do:
        raise(ArgumentError, "loop: [ladder:] names the tier #{tier}, which loop: [tiers:] lacks")
  end

  defp acyclic!(ladder, tier, path) do
    cond do
      tier in path ->
        cycle = Enum.reverse([tier | path]) |> Enum.drop_while(&(&1 != tier))

        raise ArgumentError,
              "loop: [ladder:] climbs in a cycle: #{Enum.join(cycle, " -> ")}"

      match?({n, up} when is_integer(n) and up != :restart, ladder[tier]) ->
        acyclic!(ladder, elem(ladder[tier], 1), [tier | path])

      true ->
        :ok
    end
  end
end
