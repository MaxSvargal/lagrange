defmodule Lagrange.Engine.Conversation do
  @moduledoc """
  What a thread's earlier runs said, carried into the run started next.

  A run's terminal state is final, and much relies on that; what must not end
  with a run is the conversation, so the next run is handed it as input.

  Rows, not a resumed CLI session: the agent home is per run and wiped before
  every launch, and the rows already hold what was asked, how it ended and the
  confirmed brief, surviving every node and deploy.

  ## The shape

  A list of string-keyed maps, oldest first, since it travels in a stage's
  `input` as JSON:

      %{
        "instruction" => "A booking site for my barbershop",
        "state" => "failed",
        "ended" => "failed at the designer (execution_failed)",
        "brief" => %{"business" => %{"value" => ..., "source" => "stated"}, ...},
        "confirmed" => true
      }

  `"confirmed"` is true when a person answered that run's briefing; `"brief"`
  is then what they submitted (the product's briefing answer).
  """
  @moduledoc tier: :public

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Pipelines

  # A bound on prompt length, not on memory: the latest turns are the ones a
  # continuing sentence is about.
  @limit 20

  @type turn :: %{String.t() => term()}

  @doc """
  The conversation of every run on `thread_id` that was admitted before `before`
  (a run id), or of every run when `before` is `nil`. A forked thread's
  conversation starts with its source's, up to and including the fork point
  (`agents/FR-443`).
  """
  @spec for_thread(String.t(), String.t() | nil, keyword()) :: {:ok, [turn()]} | {:error, term()}
  def for_thread(thread_id, before, opts) do
    scope = Keyword.fetch!(opts, :scope)

    with {:ok, runs} <- runs(thread_id, {:before, before}, @limit, scope) do
      {:ok, Enum.map(runs, &turn/1)}
    end
  end

  defp runs(thread_id, cut, limit, scope) do
    with {:ok, runs} <-
           Engine.list_runs_for_thread(thread_id, scope: scope, load: [gates: gates(scope)]) do
      own = cut(runs, cut)

      if length(own) >= limit,
        do: {:ok, Enum.take(own, -limit)},
        else: {:ok, lineage(thread_id, limit - length(own), scope) ++ own}
    end
  end

  defp cut(runs, {:before, nil}), do: runs
  defp cut(runs, {:before, id}), do: Enum.take_while(runs, &(&1.id != id))

  defp cut(runs, {:through, id}) do
    case Enum.find_index(runs, &(&1.id == id)) do
      nil -> []
      index -> Enum.take(runs, index + 1)
    end
  end

  # A source that cannot be read leaves the fork its own turns.
  defp lineage(thread_id, limit, scope) do
    with {:ok, %{forked_from_thread_id: source, forked_from_run_id: run_id}}
         when is_binary(source) and is_binary(run_id) <-
           Engine.get_thread(thread_id, scope: scope),
         {:ok, runs} <- runs(source, {:through, run_id}, limit, scope) do
      runs
    else
      _none -> []
    end
  end

  # ⚠️ An explicit query, as in `Lagrange.Engine.Port.Live.events/1`: a relationship
  # loaded by name drops the scope from the gate's filter policy, which then
  # fails silently and every run reads as never briefed.
  defp gates(scope) do
    Gate
    |> Ash.Query.for_read(:read, %{}, scope: scope)
    |> Ash.Query.sort(inserted_at: :asc)
  end

  @doc "One run as a turn of its conversation."
  @spec turn(Run.t()) :: turn()
  def turn(%Run{} = run) do
    confirmed = answered_brief(run)

    %{
      "instruction" => run.instruction,
      "state" => to_string(run.state),
      "ended" => ended(run),
      "brief" => confirmed || Engine.run_facts(run, authorize?: false).brief,
      "confirmed" => confirmed != nil
    }
  end

  defp answered_brief(%Run{gates: gates}) when is_list(gates) do
    gates
    |> Enum.filter(&(&1.kind in Pipelines.conversation_gates() and &1.state == :decided))
    |> List.last()
    |> case do
      %Gate{decision: %{"brief" => brief}} when is_map(brief) -> brief
      _unanswered -> nil
    end
  end

  defp answered_brief(%Run{}), do: nil

  defp ended(%Run{state: :failed, failed_stage: stage, terminal_cause: cause})
       when not is_nil(stage),
       do: "failed at the #{stage} (#{cause})"

  defp ended(%Run{state: state, terminal_cause: cause}) when not is_nil(cause),
    do: "#{state} (#{cause})"

  defp ended(%Run{state: state}), do: to_string(state)

  @doc """
  The brief a person most recently confirmed in `conversation`, or `nil`.
  """
  @spec confirmed_brief([turn()]) :: map() | nil
  def confirmed_brief(conversation) when is_list(conversation) do
    conversation
    |> Enum.filter(&(&1["confirmed"] == true and is_map(&1["brief"])))
    |> List.last()
    |> case do
      nil -> nil
      turn -> turn["brief"]
    end
  end

  @doc """
  Whether `brief` settles every briefing field to the value `confirmed` holds.

  Equality on normalized text, nothing looser: a similarity threshold
  eventually carries a changed intent through as an unchanged one.
  """
  @spec same_brief?(map() | nil, map() | nil) :: boolean()
  def same_brief?(brief, confirmed) when is_map(brief) and is_map(confirmed) do
    Enum.all?(answer_fields(), fn field ->
      value = normalized(get_in(brief, [field, "value"]))
      value != "" and value == normalized(get_in(confirmed, [field, "value"]))
    end)
  end

  def same_brief?(_brief, _confirmed), do: false

  defp normalized(value) when is_binary(value) do
    value |> String.downcase() |> String.split() |> Enum.join(" ")
  end

  defp normalized(_absent), do: ""

  @doc """
  Every word the conversation already said, for grounding a briefing:
  earlier instructions and the values a person confirmed.
  """
  @spec said(term()) :: String.t()
  def said(conversation) when is_list(conversation) do
    conversation
    |> Enum.flat_map(fn turn ->
      [turn["instruction"] | confirmed_values(turn)]
    end)
    |> Enum.filter(&is_binary/1)
    |> Enum.join(" ")
  end

  def said(_none), do: ""

  defp confirmed_values(%{"confirmed" => true, "brief" => brief}) when is_map(brief) do
    Enum.map(answer_fields(), &get_in(brief, [&1, "value"]))
  end

  defp confirmed_values(_turn), do: []

  @doc """
  The conversation as the paragraph a stage prompt ends with, or `nil` when
  there is nothing earlier to say.
  """
  @spec prompt(term(), Lagrange.Engine.Profiles.Context.t() | nil) :: String.t() | nil
  def prompt(conversation, profiles \\ nil)

  def prompt([_ | _] = conversation, profiles) do
    turns =
      Enum.map(conversation, fn turn ->
        %{
          "instruction" => inspect(turn["instruction"] || ""),
          "ended" => to_string(turn["ended"]),
          "brief" => brief_values(turn),
          "confirmed" => turn["confirmed"] == true
        }
      end)

    Lagrange.Engine.Prompt.Fragment.render(
      "fragment.section.conversation",
      "text",
      %{turns: turns},
      profiles
    )
  end

  def prompt(_none, _profiles), do: nil

  defp brief_values(%{"brief" => brief}) when is_map(brief) do
    answer_fields()
    |> Enum.map(&{&1, get_in(brief, [&1, "value"])})
    |> Enum.filter(fn {_field, value} -> is_binary(value) and value != "" end)
    |> Enum.map_join("; ", fn {field, value} -> "#{field}: #{value}" end)
  end

  defp brief_values(_turn), do: ""

  defp answer_fields,
    do: Lagrange.Engine.Pipelines.call(Lagrange.Engine.Pipelines.prompt_source(), :fields, [], [])
end
