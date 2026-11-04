defmodule Lagrange.Engine.Suggestions do
  @moduledoc """
  The person's next messages a role's execute reply may carry
  (`agents/FR-293`): the optional `suggestions` key, asked for only when the
  role's profile switches it on, and what the platform keeps of it.
  """
  @moduledoc tier: :public
  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Message
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.ReplySuggestion
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.OutputContract
  alias Lagrange.Engine.Roles.OutputContract.Key

  @name "suggestions"
  @most 4
  @label 60
  @message 500

  @doc "The reply key, never required."
  @spec key() :: Key.t()
  def key do
    %Key{
      name: @name,
      required: false,
      shape:
        ~s([{"label": "<a few words: what the person might send next>", "message": "<the sentence it sends>"}])
    }
  end

  @doc "Whether the profile of the context's execute call switches suggestions on."
  @spec on?(Context.t()) :: boolean()
  def on?(%Context{stage: stage, profiles: profiles}) do
    subject = Subjects.for_call(stage.role, Map.get(stage, :pass), :execute)

    profile =
      if profiles, do: Profiles.resolve(subject, profiles).profile, else: Defaults.for(subject)

    profile.suggestions == true
  end

  @doc "`contract` with the optional key added when `on?/1`, else unchanged."
  @spec contract(OutputContract.t(), Context.t()) :: OutputContract.t()
  def contract(%OutputContract{keys: keys} = contract, %Context{} = context) do
    if on?(context) and @name not in OutputContract.names(contract),
      do: %{contract | keys: keys ++ [key()]},
      else: contract
  end

  @doc """
  The items of a reply's `suggestions` value the platform keeps: at most
  #{@most}, each a plain `label` of at most #{@label} characters, cut at a word,
  and a `message` of at most #{@message}, the full label when absent. What is
  dropped is logged; nothing is refused.
  """
  @spec keep(term()) :: [%{String.t() => String.t()}]
  def keep(items) when is_list(items) do
    {kept, _seen} =
      items
      |> Enum.flat_map(&item/1)
      |> Enum.reduce({[], MapSet.new()}, &unique/2)

    {kept, over} = kept |> Enum.reverse() |> Enum.split(@most)
    for %{"label" => label} <- over, do: dropped("#{inspect(label)} past the first #{@most}")
    kept
  end

  def keep(other) do
    dropped("a value that is not a list: #{inspect(other, limit: 5, printable_limit: 80)}")
    []
  end

  @doc """
  Writes the kept items of `output`'s `suggestions` as the run's latest set,
  after the next steps an install already offered on the run, which a later
  set never hides. Answers `:ok` whatever happens: a failed write is logged.
  """
  @spec record(Context.t(), map()) :: :ok
  def record(%Context{run: run, stage: stage, scope: scope}, %{@name => value}) do
    case keep(value) do
      [] -> :ok
      items -> offer(run, stage, scope, Enum.take(seeded(run, scope) ++ items, @most))
    end
  end

  def record(%Context{}, _output), do: :ok

  @doc """
  Per role, the items offered since `since` and the messages that took one,
  read as `opts`' actor. Empty when either read fails.
  """
  @spec take_rates(DateTime.t(), keyword()) :: %{
          atom() => %{offered: non_neg_integer(), taken: non_neg_integer()}
        }
  def take_rates(%DateTime{} = since, opts) do
    sets =
      ReplySuggestion
      |> Ash.Query.filter(inserted_at >= ^since)
      |> Ash.Query.select([:id, :role, :items])

    with {:ok, sets} <- Ash.read(sets, opts),
         ids = Enum.map(sets, & &1.id),
         {:ok, taken} <- Ash.read(taken(ids), opts) do
      taken = Enum.frequencies_by(taken, & &1.suggestion_id)

      Enum.reduce(sets, %{}, fn set, rates ->
        counts = %{offered: length(set.items), taken: Map.get(taken, set.id, 0)}
        Map.update(rates, set.role, counts, &Map.merge(&1, counts, fn _key, a, b -> a + b end))
      end)
    else
      _error -> %{}
    end
  end

  defp taken(ids) do
    Message
    |> Ash.Query.filter(suggestion_id in ^ids)
    |> Ash.Query.select([:suggestion_id])
  end

  defp offer(run, stage, scope, items) do
    attrs = %{run_id: run.id, tenant_id: run.tenant_id, role: stage.role, items: items}

    case Engine.offer_reply_suggestion(attrs, scope: scope) do
      {:ok, _suggestion} -> :ok
      {:error, error} -> unwritten(run, error)
    end
  rescue
    error -> unwritten(run, error)
  end

  defp seeded(run, scope) do
    case Engine.list_reply_suggestions_for_run(run.id, scope: scope) do
      {:ok, sets} ->
        sets
        |> Enum.flat_map(& &1.items)
        |> Enum.filter(&Map.has_key?(&1, "next_step"))
        |> Enum.uniq()

      {:error, _unreadable} ->
        []
    end
  end

  defp unwritten(run, error) do
    reason = if is_exception(error), do: Exception.message(error), else: inspect(error)
    Logger.warning("suggestions: run #{run.id}'s set was not written: #{reason}")
  end

  defp unique(%{"label" => label} = item, {kept, seen}) do
    folded = String.downcase(label)

    if MapSet.member?(seen, folded) do
      dropped("a repeated label #{inspect(label)}")
      {kept, seen}
    else
      {[item | kept], MapSet.put(seen, folded)}
    end
  end

  defp item(%{"label" => label} = item) when is_binary(label) do
    case plain(label) do
      "" ->
        dropped("an item with an empty label")
        []

      text ->
        [%{"label" => cut(text), "message" => message(item["message"], text)}]
    end
  end

  defp item(label) when is_binary(label), do: item(%{"label" => label})

  defp item(other) do
    dropped("an item with no label: #{inspect(other, limit: 5, printable_limit: 80)}")
    []
  end

  defp message(message, label) when is_binary(message) do
    case plain(message) do
      "" -> String.slice(label, 0, @message)
      text -> String.slice(text, 0, @message)
    end
  end

  defp message(_none, label), do: String.slice(label, 0, @message)

  defp cut(text) do
    if String.length(text) <= @label, do: text, else: at_word(String.slice(text, 0, @label - 1))
  end

  defp at_word(head) do
    case :binary.matches(head, " ") do
      [] -> head <> "…"
      spaces -> binary_part(head, 0, spaces |> List.last() |> elem(0)) <> "…"
    end
  end

  defp plain(text), do: text |> String.split() |> Enum.join(" ")

  defp dropped(what), do: Logger.warning("suggestions: dropped #{what}")
end
