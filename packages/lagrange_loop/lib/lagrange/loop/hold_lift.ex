defmodule Lagrange.Loop.HoldLift do
  @moduledoc """
  The lift condition of a change hold placed with `pause --change NAME
  --lifts COND` (`coding-loop/FR-547`): `landed:<change>`,
  `handed_back:<change>`, `at:<ISO 8601 time>` or `person:<text>`, and the
  watch's pass that lifts each hold whose condition is met.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Orchestrator}
  alias Lagrange.Loop.Store.Hold

  @forms "landed:<change>, handed_back:<change>, at:<ISO 8601 time> or person:<text>"

  @doc "`:ok` for a lift the loop can test or a person lifts, else the refusal naming the four forms."
  @spec parse(String.t()) :: :ok | {:error, String.t()}
  def parse(cond) do
    case String.split(cond, ":", parts: 2) do
      [form, name] when form in ["landed", "handed_back"] and name != "" ->
        if String.match?(name, ~r/^[a-z0-9][a-z0-9-]*$/), do: :ok, else: refuse(cond)

      ["at", time] ->
        if match?({:ok, _, _}, DateTime.from_iso8601(time)), do: :ok, else: refuse(cond)

      ["person", text] when text != "" ->
        :ok

      _ ->
        refuse(cond)
    end
  end

  defp refuse(cond),
    do: {:error, "the lift #{inspect(cond)} is not one the loop understands; give #{@forms}"}

  @doc "Whether `lifts` is one of the four forms."
  @spec condition?(String.t()) :: boolean()
  def condition?(lifts), do: parse(lifts) == :ok

  @doc """
  Lifts with `lifted_by: watch` each active hold of `root` whose condition
  is met: a `landed:` change archived on `base`, a `handed_back:` change
  whose ledger `lane` entry is `handed_back`, an `at:` time passed by
  `:now`. Returns the holds lifted.
  """
  @spec lift(Path.t(), String.t(), keyword()) :: [struct()]
  def lift(root, base, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()

    holds =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(
        repo_root == ^root and
          (like(lifts, "landed:%") or like(lifts, "handed_back:%") or like(lifts, "at:%"))
      )
      |> Ash.read!()

    if holds == [] do
      []
    else
      met = met(root, base, now)

      for hold <- holds,
          met.(hold.lifts),
          do: Ash.update!(hold, %{lifted_by: "watch"}, action: :lift)
    end
  end

  defp met(root, base, now) do
    archived = archived(root, base)

    handed_back =
      for %{state: "handed_back", key: key} <- Orchestrator.list(root, kind: "lane"), do: key

    fn
      "landed:" <> change ->
        Enum.any?(archived, &(&1 == change or String.ends_with?(&1, "-" <> change)))

      "handed_back:" <> change ->
        change in handed_back

      "at:" <> time ->
        DateTime.compare(elem(DateTime.from_iso8601(time), 1), now) != :gt

      _ ->
        false
    end
  end

  defp archived(root, base) do
    case Git.run(root, ["ls-tree", "--name-only", "#{base}:openspec/changes/archive"]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  @doc "The age of `at` by `now`, in minutes, hours or days."
  @spec age(DateTime.t(), DateTime.t()) :: String.t()
  def age(at, now \\ DateTime.utc_now()) do
    minutes = max(div(DateTime.diff(now, at), 60), 0)

    cond do
      minutes < 60 -> "#{minutes}m"
      minutes < 24 * 60 -> "#{div(minutes, 60)}h"
      true -> "#{div(minutes, 24 * 60)}d"
    end
  end
end
