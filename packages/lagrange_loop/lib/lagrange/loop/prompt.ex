defmodule Lagrange.Loop.Prompt do
  @moduledoc """
  The coder's system prompt, settings layer, closing-note schema and
  prompts (`coding-loop/FR-002`, `coding-loop/FR-033`). The system prompt,
  settings and schema are constants, so every session of the role starts
  with the same prefix; every prompt puts its fixed text first.
  """
  @moduledoc tier: :internal

  @system """
  You are the coder of an unattended coding loop. Work on the task each prompt names, in the \
  checkout you were started in. When the task is done, or when you are told to reach a stable \
  point, end your turn with the closing note the output schema asks for: what you did, what is \
  fragile, and what comes next.\
  """

  @note_schema %{
    "type" => "object",
    "properties" => %{
      "done" => %{"type" => "string"},
      "fragile" => %{"type" => "string"},
      "next" => %{"type" => "string"},
      "partial" => %{"type" => "boolean"},
      "not_done" => %{"type" => "string"},
      "learned" => %{"type" => "string"},
      "stable_files" => %{"type" => "array", "items" => %{"type" => "string"}},
      "rest_tokens" => %{"type" => "integer"}
    },
    "required" => ["done", "fragile", "next"]
  }

  @soft """
  The session is near its context budget. Reach a stable point now: finish the edit in hand, \
  stop, and end the turn with a closing note marked partial that says what is done, what is \
  not, what you learned, the next step, the files that form a stable part, and your estimate \
  of the tokens the rest needs.\
  """

  @doc "The coder's system prompt, the same for every session."
  @spec system() :: String.t()
  def system, do: @system

  @doc "The closing note's JSON schema (`--json-schema`)."
  @spec note_schema() :: map()
  def note_schema, do: @note_schema

  @doc """
  The loop's settings layer: a `PostToolUse` hook that prints the file
  `LAGRANGE_LOOP_SOFT` names, which the runner writes when the session
  passes its soft limit (`coding-loop/FR-053`).
  """
  @spec settings() :: String.t()
  def settings do
    JSON.encode!(%{
      "hooks" => %{
        "PostToolUse" => [
          %{
            "matcher" => "*",
            "hooks" => [
              %{
                "type" => "command",
                "command" =>
                  ~s(test -n "$LAGRANGE_LOOP_SOFT" && cat "$LAGRANGE_LOOP_SOFT" 2>/dev/null || true)
              }
            ]
          }
        ]
      }
    })
  end

  @doc "The hook output that delivers the stable-point message to a running turn."
  @spec soft_output() :: String.t()
  def soft_output do
    JSON.encode!(%{
      "hookSpecificOutput" => %{"hookEventName" => "PostToolUse", "additionalContext" => @soft}
    })
  end

  @doc "The stable-point message."
  @spec soft_message() :: String.t()
  def soft_message, do: @soft

  @doc """
  The fixed text every coder prompt opens with: the runner commits each
  task, a git command names the worktree with one `-C`, and the budget.
  """
  @spec fixed(Path.t(), pos_integer(), non_neg_integer()) :: String.t()
  def fixed(worktree, budget, peak) do
    """
    The runner commits each task once its check passes; make no commit of your own.
    Any git command you run names the worktree with one `-C` and its absolute path: `git -C #{worktree} ...`.
    Session budget: session_tokens #{budget}, #{max(budget - peak, 0)} left.
    """
  end

  @doc """
  A session's first prompt: the skill's invocation with the change and
  the task's number, or the built-in task text when the skill is absent,
  then the handoff.
  """
  @spec first(map()) :: String.t()
  def first(ctx), do: Enum.join([ctx.fixed, task_text(ctx), notes(ctx), ctx.handoff], "\n")

  @doc "A later task of the session's batch."
  @spec next(map()) :: String.t()
  def next(ctx) do
    Enum.join(
      [
        ctx.fixed,
        switch(ctx[:switch]),
        task_text(ctx),
        notes(ctx),
        findings("Start check findings", ctx.findings)
      ],
      "\n"
    )
  end

  @doc "A repair: the carried findings and the coder's last answer (`coding-loop/FR-004`)."
  @spec repair(String.t(), [map()], String.t()) :: String.t()
  def repair(fixed, findings, last) do
    Enum.join(
      [
        fixed,
        findings("The check failed. Fix these findings", findings),
        "Your last answer:\n#{last}"
      ],
      "\n"
    )
  end

  @doc "The restart's prompt: the handoff and the failure summary, no earlier turn."
  @spec restart(map(), map()) :: String.t()
  def restart(ctx, failure) do
    Enum.join(
      [
        ctx.fixed,
        task_text(ctx),
        ctx.handoff,
        "## Failure summary\n\nAn earlier session could not pass the check on this task.",
        findings("Open findings", failure.findings),
        "Files the diff changed:\n" <> bullets(failure.files),
        "Failing steps of the last gate run:\n" <> bullets(failure.failing)
      ],
      "\n"
    )
  end

  @doc "The answer to a parked task's ask (`coding-loop/FR-005`)."
  @spec answer(String.t(), String.t(), String.t() | nil) :: String.t()
  def answer(fixed, answer, file) do
    Enum.join(
      [
        fixed,
        "A person answered your ask.",
        if(file, do: "Change request: `#{file}`", else: ""),
        "Answer:\n#{answer}"
      ],
      "\n"
    )
  end

  @doc "A `continue` after an overflow: the handoff and the partial note (`coding-loop/FR-053`)."
  @spec continue(map(), map()) :: String.t()
  def continue(ctx, note) do
    Enum.join(
      [
        ctx.fixed,
        task_text(ctx),
        ctx.handoff,
        "## Partial note of the earlier session\n\n" <> JSON.encode!(note),
        "The worktree holds the earlier session's diff. Continue from it."
      ],
      "\n"
    )
  end

  @doc "A `rewrite` after an overflow: the task again from the partial notes and the reason (`coding-loop/FR-053`)."
  @spec rewrite(map(), [map()], String.t()) :: String.t()
  def rewrite(ctx, notes, reason) do
    Enum.join(
      [
        ctx.fixed,
        task_text(ctx),
        ctx.handoff,
        "## Partial notes of the earlier sessions\n\n" <>
          Enum.map_join(notes, "\n", &JSON.encode!/1),
        "A planner or reviewer chose to rewrite this task: #{reason}",
        "The earlier diff and the task's stable parts are not in the worktree. Start the task again."
      ],
      "\n"
    )
  end

  defp task_text(%{skill: skill, task: %{plan: true}} = ctx) when is_binary(skill),
    do: "/#{skill} #{ctx.task.change}\n"

  defp task_text(%{skill: skill} = ctx) when is_binary(skill),
    do: "/#{skill} #{ctx.task.change} #{ctx.task.id}\n"

  defp task_text(ctx) do
    """
    ## Task #{ctx.task.id} of change #{ctx.task.change}

    #{ctx.task.text}
    #{ctx.brief}
    """
  end

  defp notes(ctx) do
    case Map.get(ctx, :notes, []) do
      [] -> ""
      notes -> "Notes for this run:\n" <> bullets(notes)
    end
  end

  defp switch(nil), do: ""

  defp switch(%{change: change, branch: branch, files: files}) do
    "The worktree switched to change #{change}, branch `#{branch}`. Files that differ from the previous branch:\n" <>
      bullets(files)
  end

  @doc "A titled list of findings, or the empty string when there are none."
  @spec findings(String.t(), [map()]) :: String.t()
  def findings(_title, []), do: ""

  def findings(title, findings) do
    "#{title}:\n" <>
      Enum.map_join(findings, "\n", fn f ->
        place = Enum.join(Enum.reject([f.file, f.line], &is_nil/1), ":")
        fix = if f.fix, do: " (fix: #{f.fix})", else: ""
        "- #{place} #{f.message}#{fix}"
      end) <> "\n"
  end

  defp bullets([]), do: "- none\n"
  defp bullets(items), do: Enum.map_join(items, "", &"- #{&1}\n")
end
