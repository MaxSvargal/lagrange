defmodule Lagrange.Loop.PlanCheck do
  @moduledoc """
  The plan run's check (`coding-loop/FR-017`, `coding-loop/FR-018/S2`):
  the plan may change only its change's `design.md`, `tasks.md` and
  proposed contract, so a write to `specs/`, to `contract.yaml` or to the
  change's metadata fails naming the file and line; every open task that
  waits on no one carries a `{tokens: N}` estimate within `task_share` of
  `session_tokens`; `openspec validate --strict` passes. The product's
  process gate runs beside it.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Tasks}

  @doc """
  The findings of the plan of `change` in `worktree` against `base`.
  Options: `:proposed_contract` (the settings' path), `:session_tokens`,
  `:task_share`, `:validate` (`fn dir, change -> findings end`).
  """
  @spec findings(Path.t(), String.t(), String.t(), keyword()) :: [map()]
  def findings(worktree, change, base, opts) do
    paths(worktree, change, base, opts[:proposed_contract]) ++
      estimates(worktree, change, opts[:session_tokens], opts[:task_share]) ++
      (opts[:validate] || (&validate/2)).(worktree, change)
  end

  @doc "The paths the plan changed against `base`, committed or not."
  @spec changed(Path.t(), String.t()) :: [String.t()]
  def changed(worktree, base) do
    tracked = Git.run!(worktree, ["diff", "--name-only", base]) |> String.split("\n", trim: true)

    untracked =
      Git.run!(worktree, ["ls-files", "--others", "--exclude-standard"])
      |> String.split("\n", trim: true)

    Enum.uniq(tracked ++ untracked)
  end

  defp paths(worktree, change, base, proposed) do
    dir = "openspec/changes/#{change}/"

    allowed =
      [dir <> "design.md", dir <> "tasks.md"] ++
        if(proposed, do: [dir <> proposed], else: [])

    for path <- changed(worktree, base), path not in allowed do
      {at, added} = line(worktree, base, path)
      finding(path, at, message(path, dir, proposed) <> added)
    end
  end

  defp message(path, dir, proposed) do
    cond do
      path == dir <> ".openspec.yaml" ->
        "the plan changes the change's metadata; status, priority, depends_on and exclusive stay with the person and the orchestrator"

      path == dir <> "contract.yaml" ->
        "the plan writes contract.yaml; only the approve step moves a contract there" <>
          if(proposed,
            do: ", write #{dir <> proposed}",
            else: "; set openspec: [proposed_contract:]"
          )

      String.starts_with?(path, dir <> "specs/") ->
        "the plan changes the change's specs; a person writes them"

      true ->
        "the plan changes a file outside design.md, tasks.md and the proposed contract"
    end
  end

  defp line(worktree, base, path) do
    diff =
      case Git.run(worktree, ["diff", "-U0", base, "--", path]) do
        {:ok, diff} -> String.split(diff, "\n")
        _ -> []
      end

    at =
      Enum.find_value(diff, fn l ->
        case Regex.run(~r/^@@ -\d+(?:,\d+)? \+(\d+)/, l) do
          [_, n] -> String.to_integer(n)
          _ -> nil
        end
      end)

    added =
      Enum.find_value(diff, "", fn
        "+++" <> _ -> nil
        "+" <> text -> ": `#{String.trim(text)}`"
        _ -> nil
      end)

    {at, added}
  end

  defp estimates(worktree, change, budget, share) do
    cap = round(budget * share)

    for task <- Tasks.open(worktree, change), finding = estimate(task, cap, share, budget) do
      finding
    end
  end

  @doc """
  The findings of the subtasks of a split (`coding-loop/FR-469`): each
  needs a Verify step and a `{tokens: N}` estimate within `share` of `budget`.
  """
  @spec tasks([map()], pos_integer(), number()) :: [map()]
  def tasks(tasks, budget, share) do
    cap = round(budget * share)

    for task <- tasks,
        finding = verify(task) || estimate(task, cap, share, budget),
        do: finding
  end

  defp verify(task) do
    unless task.text =~ ~r/\bverify\b/i,
      do:
        finding(
          "openspec/changes/#{task.change}/tasks.md",
          task.line,
          "task #{task.id} has no Verify step"
        )
  end

  defp estimate(%{estimate: nil} = task, _cap, _share, _budget),
    do:
      finding(
        "openspec/changes/#{task.change}/tasks.md",
        task.line,
        "task #{task.id} has no {tokens: N} estimate of the context its coder adds"
      )

  defp estimate(%{estimate: n} = task, cap, share, budget) when n > cap,
    do:
      finding(
        "openspec/changes/#{task.change}/tasks.md",
        task.line,
        "task #{task.id} estimates #{n} tokens, above #{cap} (task_share #{share} of session_tokens #{budget}); split it"
      )

  defp estimate(_task, _cap, _share, _budget), do: nil

  defp validate(worktree, change) do
    case System.find_executable("openspec") do
      nil ->
        [
          finding(
            nil,
            nil,
            "the openspec CLI is not on PATH; `openspec validate --strict` did not run"
          )
        ]

      exe ->
        case Lagrange.Loop.Spawn.cmd(exe, ["validate", change, "--strict", "--no-interactive"],
               deadline: 300_000,
               cd: worktree,
               stderr_to_stdout: true
             ) do
          {_, 0} ->
            []

          {out, _} ->
            [
              finding(
                "openspec/changes/#{change}",
                nil,
                "openspec validate --strict: " <> String.trim(out)
              )
            ]
        end
    end
  end

  defp finding(file, line, message),
    do: %{step: "plan", file: file, line: line, message: message, fix: nil}
end
