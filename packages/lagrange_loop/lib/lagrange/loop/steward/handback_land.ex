defmodule Lagrange.Loop.Steward.HandbackLand do
  @moduledoc """
  The steward lands the lanes its host's lane reports mark done
  (`lane_reports` of `Lagrange.Loop.HostProfile`): a report `NAME.report`
  whose last line is `NAME-DONE SHA`, for a `lane/NAME` of `origin` that
  `origin/main` does not hold, goes through `mix lagrange.ship lane/NAME`.
  The outcome ends the report, so a report is acted on once per hand-back:
  `NAME-LANDED`, or on a first conflict a `Pass N: merge origin/main,
  resolve, push` section appended to `NAME.task`, the lane relaunched by the
  argv of `NAME.launch` (`mix lagrange.lane launch`) and `NAME-RELAUNCHED
  pass N`; a second conflict, a red or a failed relaunch opens one
  orchestrator item `lane_land:NAME` and ends it `NAME-LAND-REFUSED`. A report
  whose last line is `NAME-FAILED REASON` opens one orchestrator item
  `lane_failed:NAME` and ends `NAME-FAILED-SEEN`. A report the account cannot
  write is left out, and the pass goes on with the others.

  A lane that still works (`coding-loop/FR-12414`) is offered too: `lane/NAME`
  checked out in a worktree of the repository, its report unended, its tip
  ticking a task `origin/main` has open. The commit is shipped by its id, so
  the branch, its worktree and the report stay as they are; `NAME.offered`
  holds the last tip offered and its outcome.

  The steward's checkout need not be the one the lanes are worktrees of, so
  their branches are looked for in each of `opts[:checkouts]` too, the ones the
  loops of the repository run in, and a commit found there is fetched by path.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Tasks
  alias Lagrange.Loop.{Git, Inbox, LaneReports, Spawn}

  @deadline 3_600_000
  @idle_hours 6

  @doc """
  Acts on the done reports in `dir` for the repository at `root`; the
  `{name, outcome}` of each. Options: `:ship` and `:launch` (the verbs),
  `:alert` (the item opener), `:config`, `:checkouts` (the lanes' other
  checkouts; an item is opened under the first).
  """
  @spec check(Path.t(), Path.t() | nil, keyword()) :: [{String.t(), String.t()}]
  def check(root, dir, opts \\ [])
  def check(_root, nil, _opts), do: []

  def check(root, dir, opts) do
    Git.run(root, ["fetch", "-q", "origin"])

    ended =
      for {name, sha} <- done(dir), ref = shippable(root, name, sha, opts) do
        outcome =
          if landed?(root, sha),
            do: {:landed, sha},
            else: ship(root, dir, {name, ref}, opts)

        {name, finish(root, dir, name, outcome, opts)}
      end

    failed =
      for {name, why} <- failed(dir),
          ours?(root, name, opts),
          do: seen(root, dir, {name, why}, opts)

    offered = for {name, tip} <- working(root, dir, opts), do: offer(root, dir, name, tip, opts)
    ended ++ failed ++ offered
  end

  defp working(root, dir, opts) do
    hours = opts[:config][:claim_lapse_hours] || @idle_hours
    since = System.os_time(:second) - hours * 3600
    format = "%(refname:lstrip=3)%09%(objectname)%09%(committerdate:unix)%09%(worktreepath)"

    for tree <- trees(root, opts),
        line <-
          lines(tree, trust(tree) ++ ["for-each-ref", "--format=" <> format, "refs/heads/lane/"]),
        [name, tip, at, <<_, _::binary>>] <- [String.split(line, "\t")],
        String.to_integer(at) > since,
        File.exists?(Path.join(dir, name <> ".report")),
        not LaneReports.finished?(dir, "lane/" <> name),
        not offered?(dir, name, tip),
        fetched?(root, tree, name, tip),
        not landed?(root, tip),
        ticks?(root, tip),
        do: {name, tip}
  end

  defp trees(root, opts),
    do: Enum.uniq([root | Enum.filter(opts[:checkouts] || [], &File.dir?/1)])

  # Another account's checkout: git reads it only when it is named as trusted.
  defp trust(tree),
    do: ["-c", "safe.directory=" <> tree, "-c", "safe.directory=" <> Path.join(tree, ".git")]

  defp fetched?(root, root, _name, _tip), do: true

  defp fetched?(root, tree, name, tip) do
    pack = Enum.join(["git" | trust(tree)] ++ ["upload-pack"], " ")
    fetch = ["fetch", "-q", "--no-tags", "--upload-pack", pack, tree, "refs/heads/lane/" <> name]

    match?({:ok, _}, Git.run(root, fetch)) and
      match?({:ok, _}, Git.run(root, ["cat-file", "-e", tip <> "^{commit}"]))
  end

  defp offered?(dir, name, tip) do
    case File.read(Path.join(dir, name <> ".offered")) do
      {:ok, text} -> String.starts_with?(text, tip)
      _ -> false
    end
  end

  defp ticks?(root, tip) do
    root
    |> lines(["diff", "--name-only", "origin/main...#{tip}", "--", "openspec/changes/*/tasks.md"])
    |> Enum.any?(&(ticked(root, tip, &1) -- ticked(root, "origin/main", &1) != []))
  end

  defp ticked(root, ref, path) do
    case Git.run(root, ["show", "#{ref}:#{path}"]) do
      {:ok, body} -> for %{id: id, box: :ticked} <- Tasks.parse(body), do: id
      _ -> []
    end
  end

  defp lines(root, args) do
    case Git.run(root, args) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  defp offer(root, dir, name, tip, opts) do
    outcome =
      case (opts[:ship] || (&ship/2)).(root, tip) do
        {out, 0} -> "landed #{landed_sha(out, tip)}"
        {out, _} -> "refused: #{tail(out)}"
      end

    File.write!(Path.join(dir, name <> ".offered"), "#{tip} #{outcome}\n")
    {name, outcome}
  end

  defp done(dir) do
    for path <- Path.wildcard(Path.join(dir, "*.report")),
        name = Path.basename(path, ".report"),
        sha = last_done(path, name),
        sha != nil,
        do: {name, sha}
  end

  defp failed(dir) do
    for path <- Path.wildcard(Path.join(dir, "*.report")),
        name = Path.basename(path, ".report"),
        [_, why] <- [last_match(path, ~r/^#{Regex.escape(name)}-FAILED\s+(.+)/)],
        do: {name, why}
  end

  defp last_match(path, regex) do
    with {:ok, %{access: :read_write}} <- File.stat(path),
         {:ok, text} <- File.read(path),
         last when is_binary(last) <- text |> String.split("\n", trim: true) |> List.last() do
      Regex.run(regex, last)
    else
      _ -> nil
    end
  end

  defp seen(root, dir, {name, why}, opts) do
    alert(root, opts, %{
      kind: "alert",
      addressee: "orchestrator",
      key: "lane_failed:" <> name,
      reason: "lane #{name} handed back failed: #{why}",
      data: %{"lane" => name, "branch" => "lane/" <> name}
    })

    line = name <> "-FAILED-SEEN"
    File.write!(Path.join(dir, name <> ".report"), line <> "\n", [:append])
    {name, line}
  end

  defp last_done(path, name) do
    case last_match(path, ~r/^#{Regex.escape(name)}-DONE\s+([0-9a-f]{7,40})\b/) do
      [_, sha] -> sha
      _ -> nil
    end
  end

  # What `mix lagrange.ship` takes for a done lane: its branch of `origin`, else
  # its commit from the checkout that has the branch, else nil.
  defp shippable(root, name, sha, opts) do
    cond do
      Git.ancestor?(root, sha, "origin/lane/" <> name) -> "lane/" <> name
      Enum.any?(holders(root, name, opts), &fetched?(root, &1, name, sha)) -> sha
      ref?(root, "origin/lane/" <> name) -> "lane/" <> name
      true -> nil
    end
  end

  # A lane that failed may never have pushed its branch.
  defp ours?(root, name, opts),
    do: ref?(root, "origin/lane/" <> name) or holders(root, name, opts) != []

  defp holders(root, name, opts),
    do: Enum.filter(trees(root, opts), &ref?(&1, "refs/heads/lane/" <> name))

  defp ref?(tree, ref),
    do: match?({:ok, _}, Git.run(tree, trust(tree) ++ ["rev-parse", "--verify", "-q", ref]))

  defp landed?(root, sha),
    do: match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", sha, "origin/main"]))

  defp ship(root, dir, {name, branch}, opts) do
    case (opts[:ship] || (&ship/2)).(root, branch) do
      {out, 0} ->
        {:landed, landed_sha(out, branch)}

      {out, _} ->
        if out =~ "conflicted, for one agent",
          do: conflict(root, dir, name, conflicted(out, branch), opts),
          else: {:refused, "mix lagrange.ship #{branch} did not land it: #{tail(out)}"}
    end
  end

  @doc "`mix lagrange.ship` of `branch`, a branch or a commit, at `root`: its output and exit status."
  @spec ship(Path.t(), String.t()) :: {String.t(), non_neg_integer()}
  def ship(root, branch),
    do:
      Spawn.cmd("mix", ["lagrange.ship", branch],
        cd: root,
        stderr_to_stdout: true,
        deadline: @deadline
      )

  defp landed_sha(out, branch) do
    case Regex.run(~r/^landed: #{Regex.escape(branch)} at (\S+)/m, out) do
      [_, sha] -> sha
      nil -> ""
    end
  end

  defp conflicted(out, branch) do
    case Regex.run(~r/^  #{Regex.escape(branch)}: (.+)$/m, out) do
      [_, paths] -> paths
      nil -> "files the ship names"
    end
  end

  defp conflict(root, dir, name, paths, opts) do
    report = Path.join(dir, name <> ".report")
    passes = Regex.scan(~r/^#{Regex.escape(name)}-RELAUNCHED/m, File.read!(report)) |> length()
    pass = passes + 2

    if passes > 0 do
      {:refused, "lane/#{name} conflicts with main again after pass #{pass - 1}: #{paths}"}
    else
      File.write!(Path.join(dir, name <> ".task"), section(name, pass, paths), [:append])

      case (opts[:launch] || (&launch/3)).(root, dir, name) do
        :ok -> {:relaunched, pass}
        {:error, why} -> {:refused, "lane/#{name} conflicts with main and #{why}: #{paths}"}
      end
    end
  end

  defp section(name, pass, paths) do
    """

    ## Pass #{pass}: merge origin/main, resolve, push

    `mix lagrange.ship lane/#{name}` refused the hand-back on a conflict with main in #{paths}.
    Merge current origin/main into lane/#{name}, resolve each conflict keeping both sides' intent,
    compile and run the focused tests of the files you resolved, commit, push lane/#{name}, and end
    the report with a new `#{name}-DONE <tip>` line.
    """
  end

  defp launch(root, dir, name) do
    with {:ok, text} <- File.read(Path.join(dir, name <> ".launch")),
         [_ | _] = args <- OptionParser.split(String.trim(text)),
         {_, 0} <- Spawn.cmd("mix", args, cd: root, stderr_to_stdout: true, deadline: @deadline) do
      :ok
    else
      {:error, _} -> {:error, "#{name}.launch names no launch"}
      [] -> {:error, "#{name}.launch is empty"}
      {out, status} -> {:error, "its relaunch exited #{status}: #{tail(out)}"}
    end
  end

  defp finish(root, dir, name, outcome, opts) do
    line =
      case outcome do
        {:landed, sha} ->
          "#{name}-LANDED #{sha}"

        {:relaunched, pass} ->
          "#{name}-RELAUNCHED pass #{pass}"

        {:refused, why} ->
          alert(root, opts, %{
            kind: "alert",
            addressee: "orchestrator",
            key: "lane_land:" <> name,
            reason: why,
            data: %{"lane" => name, "branch" => "lane/" <> name}
          })

          "#{name}-LAND-REFUSED #{why}"
      end

    File.write!(Path.join(dir, name <> ".report"), line <> "\n", [:append])
    line
  end

  defp alert(root, opts, attrs) do
    case opts[:alert] do
      nil ->
        Inbox.alert(List.first((opts[:checkouts] || []) -- [root], root), opts[:config], attrs)

      fun ->
        fun.(attrs)
    end
  end

  defp tail(out),
    do:
      out
      |> String.split("\n", trim: true)
      |> Enum.take(-3)
      |> Enum.join(" / ")
      |> String.slice(0, 300)
end
