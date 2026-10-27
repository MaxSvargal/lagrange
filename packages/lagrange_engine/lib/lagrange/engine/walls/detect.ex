defmodule Lagrange.Engine.Walls.Detect do
  @moduledoc """
  The pure detectors of the walls recognised when a stage finishes
  (`agents/FR-291`).

  `repeated_tool_call` and `edit_drought` fold over a stage's tool calls in
  the order they were made, one page at a time: `new/1` starts a fold,
  `step/2` takes one call, `walls/1` reads what it found. The thresholds are
  module attributes, not configuration.

  A call is `%{id, name, input}`: its first announcement and its completion
  share an id and are one call.
  """

  alias Lagrange.Engine.Digest
  alias Lagrange.Engine.Pipelines

  # Three in a row: equal tool name and equal canonical input.
  @repeat_threshold 3
  # Calls since the last call to a file-writing tool.
  @drought_threshold 25
  @writing_tools ~w(Write Edit MultiEdit NotebookEdit)

  @doc "The thresholds, for tests and the admin's code table."
  def thresholds, do: %{repeated_tool_call: @repeat_threshold, edit_drought: @drought_threshold}

  @doc "The tools that end an `edit_drought`."
  def writing_tools, do: @writing_tools

  defstruct role: nil,
            droughts?: false,
            last: nil,
            run: 0,
            repeats: 0,
            repeated_tool: nil,
            longest_repeat: 0,
            drought: 0,
            drought_tools: MapSet.new(),
            droughts: 0,
            drought_facts: nil

  @type t :: %__MODULE__{}

  @doc "A fold for a stage of `role`."
  @spec new(atom()) :: t()
  def new(role),
    do: %__MODULE__{
      role: role,
      droughts?: Pipelines.capability(Pipelines.owner(role), role, :droughts)
    }

  @doc "Folds one call into the state."
  @spec step(t(), %{name: String.t(), input: term()}) :: t()
  def step(%__MODULE__{} = state, %{name: name} = call) do
    state |> repeat(name, Map.get(call, :input)) |> drought(name)
  end

  defp repeat(state, name, input) do
    key = {name, Digest.canonical(input)}
    run = if state.last == key, do: state.run + 1, else: 1

    # A run reaching the threshold is one occurrence however long it grows.
    state =
      if run == @repeat_threshold,
        do: %{state | repeats: state.repeats + 1, repeated_tool: name},
        else: state

    %{state | last: key, run: run, longest_repeat: max(state.longest_repeat, run)}
  end

  defp drought(state, name) when name in @writing_tools,
    do: %{state | drought: 0, drought_tools: MapSet.new()}

  defp drought(state, name) do
    count = state.drought + 1
    tools = MapSet.put(state.drought_tools, name)

    # One occurrence per drought, counted when it reaches the threshold.
    if count >= @drought_threshold and state.drought < @drought_threshold do
      %{
        state
        | drought: count,
          drought_tools: tools,
          droughts: state.droughts + 1,
          drought_facts: %{"calls" => count, "tools" => Enum.sort(tools)}
      }
    else
      facts =
        if count >= @drought_threshold,
          do: %{"calls" => count, "tools" => Enum.sort(tools)},
          else: state.drought_facts

      %{state | drought: count, drought_tools: tools, drought_facts: facts}
    end
  end

  @doc """
  The walls the fold found, as `{code, count, facts}`. `edit_drought` is a
  wall only of a role declaring `droughts`.
  """
  @spec walls(t()) :: [{atom(), pos_integer(), map()}]
  def walls(%__MODULE__{} = state) do
    repeated =
      if state.repeats > 0,
        do: [
          {:repeated_tool_call, state.repeats,
           %{"tool" => state.repeated_tool, "longest" => state.longest_repeat}}
        ],
        else: []

    drought =
      if state.droughts? and state.droughts > 0,
        do: [{:edit_drought, state.droughts, state.drought_facts}],
        else: []

    repeated ++ drought
  end

  @doc """
  The identity of a verifier's failure set: the digest of its failures,
  each normalised (trimmed, lower case, whitespace collapsed), as a set.
  `nil` for a stage that named no failure.

  The verifier's output contract states each failure as one sentence with no
  stable identifier, so the text is what identifies it.
  """
  @spec failure_set(map() | nil) :: String.t() | nil
  def failure_set(%{"verified" => false, "failures" => [_ | _] = failures}) do
    failures
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&normalise/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
    |> Enum.sort()
    |> case do
      [] -> nil
      set -> Digest.canonical(set)
    end
  end

  def failure_set(_output), do: nil

  defp normalise(text),
    do: text |> String.downcase() |> String.split() |> Enum.join(" ")
end
