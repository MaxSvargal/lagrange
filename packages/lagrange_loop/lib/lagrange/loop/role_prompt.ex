defmodule Lagrange.Loop.RolePrompt do
  @moduledoc """
  A role's prompt as fields, not instructions (`coding-loop/FR-143`): the
  skill invocation line, the role, the change, the task ids, the budget,
  the role's stop rules, the escalation rule, the tool list and the line
  naming `lagrange-lane-protocol`, then the data the role cannot fetch
  with its tools. Every piece of know-how lives in the skill the first
  line invokes; the same fields render the same bytes on every host.
  """
  @moduledoc tier: :internal

  @stop %{
    coder: [
      "The runner commits each task once its check passes and merges the base into the branch before each turn; " <>
        "make no commit or merge of your own unless an answer's prompt or a standing setting's turn hands you a conflicted merge to commit, " <>
        "and any git command you run names the worktree with one `-C` and its absolute path: " <>
        "`git -C WORKTREE ...`.",
      "At the soft share, reach a stable point and end the turn with a partial closing note.",
      "Make all of a task's edits first, then run `mix format` and the focused `mix test` of the task's test files (`mix lagrange.focus FILE`) in the foreground, fix what fails, " <>
        "then end each task's turn with the closing note's JSON: the runner's check after the turn is " <>
        "the task's proof, and its findings come back as your next prompt."
    ],
    planner: [
      "The runner commits the change's planning files; make no commit of your own.",
      "At the soft share, reach a stable point and end the turn with a partial closing note.",
      "End the turn with the closing note's JSON."
    ],
    reviewer: ["Write nothing.", "End with the verdict's JSON."]
  }

  @escalation "A question the files cannot answer goes into the closing note, never to a person directly."

  @tools %{
    coder: "Read,Edit,Write,Bash,Grep,Glob,Skill,Agent,TaskStop",
    planner: nil,
    reviewer: "Read,Grep,Glob"
  }

  @doc """
  The agent CLI's `--tools` list of a role, or nil when the role takes
  every tool. The coder gets Monitor only under `turn_waits: :allow`
  (`coding-loop/FR-481`), and `Agent` for the scout only under `:deny` and
  when `scout` is true (`coding-loop/FR-2160`).
  """
  @spec tools(atom(), :deny | :allow, boolean()) :: String.t() | nil
  def tools(role, turn_waits \\ :deny, scout \\ true)

  def tools(:coder, :allow, _scout),
    do: String.replace(@tools.coder, ",Agent,TaskStop", ",Monitor,TaskStop")

  def tools(:coder, :deny, false), do: String.replace(@tools.coder, ",Agent", "")
  def tools(role, _turn_waits, _scout), do: Map.fetch!(@tools, role)

  defp tools_line(role, turn_waits, scout) do
    case tools(role, turn_waits, scout) do
      nil -> "every tool the product's project settings allow"
      list -> String.replace(list, ",", ", ")
    end
  end

  @protocol "Follow `lagrange-lane-protocol`."

  defstruct role: :coder,
            skill: nil,
            change: nil,
            tasks: [],
            session_tokens: nil,
            soft: nil,
            left: nil,
            turns: nil,
            worktree: nil,
            turn_waits: :deny,
            scout: true,
            data: []

  @type t :: %__MODULE__{}

  @doc "The fixed text's lines as `{field, line}`, in field order."
  @spec lines(t()) :: [{atom(), String.t()}]
  def lines(%__MODULE__{} = p) do
    invoke = if p.skill, do: [{:invoke, invocation(p)}], else: []

    invoke ++
      [
        {:role, "Role: #{p.role}"},
        {:change, "Change: #{p.change}"},
        {:tasks, "Tasks: #{tasks(p.tasks)}"},
        {:budget, "Budget: " <> budget(p)}
      ] ++
      Enum.map(Map.fetch!(@stop, p.role), &{:stop, "Stop: " <> stop(&1, p)}) ++
      [
        {:escalation, "Escalation: " <> @escalation},
        {:tools, "Tools: " <> tools_line(p.role, p.turn_waits, p.scout)},
        {:protocol, @protocol}
      ]
  end

  @doc "The fixed text: the field lines, each ending in a newline."
  @spec fixed(t()) :: String.t()
  def fixed(%__MODULE__{} = p), do: Enum.map_join(lines(p), "", fn {_f, line} -> line <> "\n" end)

  @doc "The whole prompt: the fixed text, then each non-empty data part."
  @spec render(t()) :: String.t()
  def render(%__MODULE__{} = p) do
    Enum.join([fixed(p) | Enum.reject(p.data, &(&1 in [nil, ""]))], "\n")
  end

  defp invocation(%{role: :coder, tasks: [first | _]} = p), do: "/#{p.skill} #{p.change} #{first}"
  defp invocation(p), do: "/#{p.skill} #{p.change}"

  defp tasks([]), do: "none"
  defp tasks(ids), do: Enum.join(ids, ", ")

  defp budget(p) do
    [
      "session_tokens #{p.session_tokens || "none"}",
      if(p.soft, do: "soft share at #{p.soft}"),
      if(p.left, do: "#{p.left} left"),
      "turns #{p.turns || "unlimited"}"
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
  end

  defp stop(rule, %{worktree: wt}) when is_binary(wt), do: String.replace(rule, "WORKTREE", wt)
  defp stop(rule, _p), do: rule
end
