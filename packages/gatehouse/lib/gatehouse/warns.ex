defmodule Gatehouse.Warns do
  @moduledoc """
  The owner and the end of a step's warning (`verification/FR-1176`). A
  warned step's text ends with its `warns:` date and change. In `prepush` and
  `openspec_check` a warned step fails when it declares no `warns:`, its date
  has passed, or its change is neither open nor archived; `precommit` keeps
  the warning, and so does every gate for a step keyed on the actor, whose
  warning is a non-agent's report (`testing/FR-1343`), and for a step with
  `warns: :report`, whose requirement makes its warning a standing report
  (`deps.audit`, `testing/FR-297`; `complexity`, `testing/FR-299`).
  """

  alias Gatehouse.{Result, Step}

  @ending [:prepush, :openspec_check]

  @typedoc "What a run that ends warnings judges against: the date and the OpenSpec directory."
  @type ending :: [today: Date.t(), openspec: Path.t()]

  @doc "Whether a run of `gate` ends warnings."
  @spec ends?(atom()) :: boolean()
  def ends?(gate), do: gate in @ending

  @doc "The `warns:` option of `Gatehouse.Gates.run/2` for a run of `gate` under `root`."
  @spec option(atom(), Path.t(), Date.t() | nil) :: [warns: ending()] | []
  def option(gate, root, today \\ nil) do
    if ends?(gate),
      do: [warns: [today: today || today(), openspec: Path.join(root, "openspec")]],
      else: []
  end

  @doc """
  The date a run judges end dates at: today, plus the days of
  `GATEHOUSE_WARNS_AHEAD`, which the train sets to 1 so that a tree red by
  tomorrow is red in the train before it is on `main` (`verification/FR-9137`).
  """
  @spec today(String.t() | nil) :: Date.t()
  def today(ahead \\ Gatehouse.Config.env("GATEHOUSE_WARNS_AHEAD")) do
    case ahead && Integer.parse(ahead) do
      {days, ""} when days > 0 -> Date.add(Date.utc_today(), days)
      _ -> Date.utc_today()
    end
  end

  @doc """
  `result` with its warning tagged by the step's `warns:`, and failed when
  `ending` is given, the step is neither keyed on the actor nor a standing
  report, and the warning has
  no owner, has ended, or names an unknown change.
  """
  @spec judge(Result.t(), ending() | nil) :: Result.t()
  def judge(%Result{step: %Step{} = step} = result, ending) do
    if warned?(result) do
      text = tagged(result.message, step.warns)

      case ending && not step.actor && step.warns != :report && reason(step, ending) do
        reason when is_binary(reason) ->
          %{
            result
            | status: :failed,
              message: Enum.join(Enum.reject([reason, text], &is_nil/1), "\n")
          }

        _ ->
          %{result | message: text}
      end
    else
      result
    end
  end

  def judge(result, _ending), do: result

  defp warned?(%Result{status: :warned}), do: true

  defp warned?(%Result{status: status, message: message}),
    do: status in [:earlier, :cached] and is_binary(message)

  defp tagged(text, warns) when warns in [nil, :report], do: text

  defp tagged(text, warns) do
    tag = "(until #{warns[:until]}, #{warns[:change]})"

    cond do
      text in [nil, ""] -> tag
      String.ends_with?(text, tag) -> text
      true -> text <> " " <> tag
    end
  end

  defp reason(%Step{name: name, warns: nil}, _ending),
    do:
      "`#{name}` warned with no `warns:`, so it names no change and no date: declare " <>
        "`warns: [change: ID, until: DATE]` on the step (verification/FR-1176)"

  defp reason(%Step{name: name, warns: warns}, ending) do
    change = warns[:change]
    until = warns[:until]

    cond do
      not match?(%Date{}, until) or not is_binary(change) ->
        "`#{name}` declares `warns: #{inspect(warns)}`, not a change id and a date (verification/FR-1176)"

      Date.compare(ending[:today], until) == :gt ->
        "`#{name}`'s warning ended on #{until} (#{change}): fix what it reports, or move the date in `#{change}`"

      not known?(ending[:openspec], change) ->
        "`#{name}`'s warning names the change `#{change}`, which is neither open nor archived"

      true ->
        nil
    end
  end

  defp known?(openspec, change) do
    changes = Path.join(openspec, "changes")

    File.dir?(Path.join(changes, change)) or
      changes
      |> Path.join("archive")
      |> File.ls()
      |> case do
        {:ok, names} -> Enum.any?(names, &archived?(&1, change))
        {:error, _} -> false
      end
  end

  defp archived?(name, change),
    do: String.match?(name, ~r/\A\d{4}-\d{2}-\d{2}-#{Regex.escape(change)}\z/)
end
