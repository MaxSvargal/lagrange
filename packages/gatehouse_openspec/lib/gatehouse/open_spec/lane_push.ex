defmodule Gatehouse.OpenSpec.LanePush do
  @moduledoc """
  The one push a lane makes (`coding-loop/FR-495`). It checks that HEAD is
  on a `lane/NAME` branch, that the worktree is clean and that the verdict
  record holds an `ok` `precommit` verdict for HEAD's tree, then runs one
  plain `git push server HEAD:refs/heads/BRANCH`. It takes no remote, ref
  or flag, never forces, never rebases, and skips the push when `server`
  already holds HEAD. Each refusal names its fix and pushes nothing. A
  push records HEAD and the sha the remote holds as the hand-back record's
  `landing` tip (`coding-loop/FR-955`). The push sets the hooks of a clone
  that names none (`landing/FR-010`). It needs an `ok` `handback-cheap`
  verdict of HEAD on a merge with the remote base's current tip (`gates/FR-083`).
  """

  alias Gatehouse.Verdicts
  alias Gatehouse.OpenSpec.{ChangeClaim, Lane}

  @remote "server"

  @doc """
  Pushes the lane at `path`. `:git` names another `git` executable. Returns
  the hand-back block to print, or `{:error, reason}`.
  """
  @spec push(Path.t(), keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def push(path, opts \\ []) do
    git = opts[:git] || "git"

    with {:ok, branch} <- lane_branch(path, git),
         :ok <- clean(path, git),
         {:ok, head} <- green(path, git),
         :ok <- remote(path, git),
         :ok <- cheap(path, head),
         _set_or_kept = Gatehouse.Githooks.install(path),
         :ok <- claim_deferred(path, branch, git),
         :ok <- send_head(path, branch, head, git) do
      {:ok, block(path, branch, head)}
    end
  end

  defp lane_branch(path, git) do
    case git(path, ["symbolic-ref", "--short", "-q", "HEAD"], git) do
      {"lane/" <> name = branch, 0} when name != "" ->
        {:ok, branch}

      {out, _} ->
        {:error,
         "#{inspect(out)} is not a lane branch; nothing pushed\n" <>
           "fix: work on a `lane/NAME` branch, started with `mix gatehouse.lane.new NAME`"}
    end
  end

  defp clean(path, git) do
    case git(path, ["status", "--porcelain", "--untracked-files=all"], git) do
      {"", 0} ->
        :ok

      {out, 0} ->
        paths = out |> String.split("\n", trim: true) |> Enum.map_join("\n", &("  " <> &1))

        {:error,
         "#{path} holds uncommitted work; nothing pushed:\n#{paths}\n" <>
           "fix: commit it (mix gatehouse.openspec.task_commit) or remove it, then run this again"}

      {out, _} ->
        {:error, "cannot read the status of #{path}; nothing pushed:\n" <> String.trim(out)}
    end
  end

  defp green(path, git) do
    with {head, 0} <- git(path, ["rev-parse", "HEAD"], git),
         {tree, 0} <- git(path, ["rev-parse", "HEAD^{tree}"], git) do
      verdict(path, String.trim(head), String.trim(tree))
    else
      {out, _} -> {:error, "cannot read HEAD of #{path}; nothing pushed:\n" <> String.trim(out)}
    end
  end

  defp verdict(path, head, tree) do
    case Verdicts.fetch(path, tree, "precommit") do
      %{"status" => "ok"} ->
        {:ok, head}

      %{"status" => status} = row ->
        {:error,
         "the last precommit on this tree is #{status}; nothing pushed\n" <>
           Verdicts.describe(row) <> "\nfix: fix the findings, then run `mix precommit`"}

      nil ->
        {:error,
         "no precommit verdict is recorded for HEAD's tree; nothing pushed\n" <>
           "fix: run `mix precommit` on this commit, or a seat's precommit that records its verdict, then run this again"}
    end
  end

  @cheap "fix: run `mix gatehouse.handback --cheap`, then run this again"

  defp cheap(path, head) do
    with {:ok, ref} <- Gatehouse.Handback.remote_base(path),
         {tip, 0} <- git(path, ["rev-parse", ref], "git") do
      tip = String.trim(tip)

      path
      |> Verdicts.all()
      |> Enum.filter(&(&1["gate"] == "handback-cheap" and &1["commit"] == head))
      |> List.last()
      |> judged(tip)
    else
      {:error, reason} -> {:error, reason <> "; nothing pushed"}
      {out, _} -> {:error, "cannot read the remote base; nothing pushed:\n" <> String.trim(out)}
    end
  end

  defp judged(%{"status" => "ok", "base" => tip}, tip), do: :ok

  defp judged(%{"status" => "ok", "base" => base}, tip) do
    {:error,
     "the cheap checks passed on a merge with #{base}, and the base is now #{tip}; nothing pushed\n" <>
       @cheap}
  end

  defp judged(%{} = row, _tip),
    do: {:error, "nothing pushed: " <> Verdicts.describe(row) <> "\n" <> @cheap}

  defp judged(nil, _tip),
    do: {:error, "HEAD's merge with the base has no cheap verdict; nothing pushed\n" <> @cheap}

  defp remote(path, git) do
    case git(path, ["remote", "get-url", @remote], git) do
      {_, 0} -> :ok
      _ -> {:error, "no remote #{@remote}; nothing pushed\nfix: git remote add #{@remote} URL"}
    end
  end

  @doc false
  @spec claim_deferred(Path.t()) :: :ok | {:error, String.t()}
  def claim_deferred(path) do
    case git(path, ["symbolic-ref", "--short", "-q", "HEAD"], "git") do
      {branch, 0} -> claim_deferred(path, branch, "git")
      _ -> :ok
    end
  end

  # The claims a task commit could not take because the remote was silent
  # (`coding-loop/FR-2176`) are taken before the push; another holder refuses it.
  defp claim_deferred(path, branch, _git) do
    openspec = Gatehouse.OpenSpec.settings(path)[:root]

    changes =
      for %{"data" => %{"branch" => ^branch, "change" => change}} <-
            Gatehouse.Events.read(path, with_test: true, kind: "claim_deferred"),
          uniq: true,
          do: change

    Enum.find_value(changes, :ok, fn change ->
      case ChangeClaim.take(path, openspec, change) do
        {:error, reason} -> {:error, reason <> "; nothing pushed"}
        _ -> nil
      end
    end)
  end

  defp send_head(path, branch, head, git) do
    case remote_sha(path, branch, git) do
      {:ok, ^head} -> :ok
      {:ok, _} -> do_push(path, branch, head, git)
      {:error, message} -> {:error, message}
    end
  end

  defp do_push(path, branch, head, git) do
    case git(path, ["push", @remote, "HEAD:refs/heads/" <> branch], git) do
      {_, 0} ->
        case remote_sha(path, branch, git) do
          {:ok, ^head} -> :ok
          _ -> {:error, "#{@remote} does not hold #{head} on #{branch} after the push"}
        end

      {out, _} ->
        {:error, rejected(path, branch, out, git)}
    end
  end

  defp rejected(path, branch, out, git) do
    held =
      case remote_sha(path, branch, git) do
        {:ok, sha} when sha != "" ->
          "#{@remote}/#{branch} holds #{sha}, which HEAD does not contain; "

        _ ->
          ""
      end

    "the push to #{@remote} was refused; #{held}nothing was rebased or forced:\n" <>
      String.trim(out) <> "\nfix: report it to the orchestrator, who decides how the lane moves"
  end

  defp remote_sha(path, branch, git) do
    case git(path, ["ls-remote", @remote, "refs/heads/" <> branch], git) do
      {out, 0} -> {:ok, out |> String.split() |> List.first() |> Kernel.||("")}
      {out, _} -> {:error, "cannot read #{@remote}: " <> String.trim(out)}
    end
  end

  defp block(path, branch, head) do
    pushed = "Pushed: #{@remote} #{branch} at #{head}"
    Gatehouse.LaneReport.tip(path, head, head, @remote)

    case Lane.report(path) do
      {:ok, report} -> pushed <> "\n" <> handback(report, branch, head)
      {:error, message} -> pushed <> "\n(the lane report could not be written: #{message})"
    end
  end

  defp handback(report, branch, head) do
    tasks = get_in(report, ["tasks", "items"]) || []
    ids = get_in(report, ["ids", "items"]) || []
    {checks, notes} = Enum.split_with(report["notes"] || [], &(&1["kind"] == "live-check"))

    [
      "## Hand-back: #{report["lane"] || branch}",
      "Head: #{head} on #{branch}",
      "Tasks: " <> list(tasks, &task/1),
      "Ids taken: " <> list(ids, & &1),
      "Lines: #{report["lines"] || "none"}",
      "Gates: " <> gates(report["verdicts"]),
      "Live check: " <> live_check(checks),
      "Notes: " <> list(notes, &"#{&1["kind"]}: #{&1["text"]}")
    ]
    |> Enum.join("\n")
  end

  defp live_check([]),
    do: ~s(missing: for a fix, mix gatehouse.lane.note live-check "COMMAND -> EXPECTED")

  defp live_check(checks), do: list(checks, & &1["text"])

  defp list([], _line), do: "none"
  defp list(items, line), do: Enum.map_join(items, "; ", line)

  defp task(t) do
    "#{t["id"]} - #{t["verify"] || "no verify step"}" <>
      if(t["missing"] in [nil, []],
        do: " - Fault-injection: #{t["fault_injection"]} / Caught-by: #{t["caught_by"]}",
        else: " - missing " <> Enum.join(t["missing"], ", ")
      )
  end

  defp gates(rows) when is_list(rows) and rows != [],
    do: Enum.map_join(rows, "; ", &"#{&1["gate"]} #{&1["status"]}")

  defp gates(_), do: "none recorded"

  defp git(path, args, git) do
    {out, status} = System.cmd(git, args, cd: path, stderr_to_stdout: true)
    {String.trim(out), status}
  end
end
