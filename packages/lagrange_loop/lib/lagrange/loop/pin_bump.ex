defmodule Lagrange.Loop.PinBump do
  @moduledoc """
  Moves a product's Lagrange pin to each new stable tag through the
  product's own gates (`coding-loop/FR-653`). Each watch tick passes the
  base here; when the base's `mix.lock` pins Lagrange by git and the newest
  `stable-*` tag of the pin's URL descends from the locked commit, it runs
  `mix lagrange.upgrade TAG --json` on the branch `lagrange-pin/TAG` cut
  from the base head, commits the result with the task's message and lands
  it through the land queue graded by `finish_gate`. A red step leaves the
  pin and opens one `pin-bump:TAG` item; the tag is tried again an hour
  after its last failure, three times in all (`coding-loop/FR-10315`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Gate, Git, Inbox, Land, Worktree}
  alias Lagrange.Loop.Store.{Event, Hold}

  @prefix "stable-"
  @message "tmp/lagrange_upgrade_message.txt"
  @tail 20
  @tries 3
  @retry_s 3600

  @type result ::
          :off
          | :current
          | :tried
          | {:waiting, String.t()}
          | {:landed, %{tag: String.t(), merge: String.t()}}
          | {:failed, %{tag: String.t(), step: String.t()}}

  @doc """
  Moves the pin of `root`'s base `base` when a newer stable tag exists.
  Options: `:upgrade` (`fn dir, tag -> {output, status} end`, default `mix
  lagrange.upgrade TAG --json`), `:grade` (`fn worktree -> Gate.check() end`,
  default the `finish_gate` of `config`), `:prepare` (the worktree's
  preparation, default true), `:worktrees` and `:now`.
  """
  @spec tick(Path.t(), String.t(), keyword(), keyword()) :: result()
  def tick(root, base, config, opts \\ []) do
    with {:ok, url, locked} <- pin(root, base),
         {:ok, tag, sha} <- newest(root, url),
         :ok <- newer(root, url, locked, tag, sha),
         :ok <- untried(root, tag, opts[:now] || DateTime.utc_now()),
         :ok <- unpaused(root) do
      bump(root, base, tag, config, opts)
    end
  end

  defp pin(root, base) do
    with {:ok, lock} <- Git.run(root, ["show", base <> ":mix.lock"]),
         [_, url, sha] <- Regex.run(~r/"lagrange": \{:git, "([^"]+)", "([0-9a-f]+)"/, lock) do
      if File.dir?(Path.join(root, "deps/lagrange")),
        do: {:ok, url, sha},
        else: {:waiting, "deps/lagrange is missing; run mix deps.get"}
    else
      _ -> :off
    end
  end

  defp newest(root, url) do
    with {:ok, out} <- Git.run(root, ["ls-remote", "--tags", url, @prefix <> "*"]),
         tags = tags(out),
         false <- tags == %{} do
      {tag, sha} = Enum.max_by(tags, &elem(&1, 0))
      {:ok, tag, sha}
    else
      _ -> :current
    end
  end

  # The peeled commit of each tag: an annotated tag's `^{}` line wins.
  defp tags(out) do
    out
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split(&1, "\t"))
    |> Enum.reduce(%{}, fn
      [sha, "refs/tags/" <> ref], acc ->
        case String.split(ref, "^{}") do
          [tag, ""] -> Map.put(acc, tag, sha)
          [tag] -> Map.put_new(acc, tag, sha)
        end

      _, acc ->
        acc
    end)
  end

  # The locked commit's own clone, `deps/lagrange`, fetches the tag and
  # judges the ancestry, so a tag older than the pin never moves it back.
  defp newer(_root, _url, sha, _tag, sha), do: :current

  defp newer(root, url, locked, tag, sha) do
    deps = Path.join(root, "deps/lagrange")

    cond do
      match?({:error, _}, Git.run(deps, ["fetch", "-q", url, "refs/tags/#{tag}"])) ->
        {:waiting, "#{tag} could not be fetched from #{url}"}

      match?({:ok, _}, Git.run(deps, ["merge-base", "--is-ancestor", locked, sha])) ->
        :ok

      true ->
        :current
    end
  end

  # coding-loop/FR-10315: a failed tag is tried again an hour after its last try, three tries in all.
  defp untried(root, tag, now) do
    tries = fn read, args ->
      Event
      |> Ash.Query.for_read(read, Map.put(args, :repo_root, root))
      |> Ash.Query.filter(kind == "pin_bump" and data[:tag] == ^tag)
    end

    case Ash.read_one!(tries.(:last_of_kind, %{kind: "pin_bump"})) do
      nil ->
        :ok

      %{data: %{"outcome" => "failed"}} = last ->
        if DateTime.diff(now, last.inserted_at) >= @retry_s and
             Ash.count!(tries.(:in_repo, %{})) < @tries,
           do: :ok,
           else: :tried

      _ ->
        :tried
    end
  end

  defp unpaused(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == "all" and (is_nil(repo_root) or repo_root == ^root))
    |> Ash.read!()
    |> case do
      [] -> :ok
      [hold | _] -> {:waiting, "the base is paused by #{hold.by}: #{hold.reason}"}
    end
  end

  defp bump(root, base, tag, config, opts) do
    branch = "lagrange-pin/" <> tag

    dir =
      Path.join(
        opts[:worktrees] || Path.join(Path.dirname(root), Path.basename(root) <> ".loop"),
        "pin-bump"
      )

    _ = Git.run(root, ["worktree", "remove", "--force", dir])
    _ = Git.run(root, ["branch", "-D", branch])
    head = Git.run!(root, ["rev-parse", base <> "^{commit}"])

    result =
      with :ok <-
             created(Worktree.create(root, dir, branch, head, Keyword.take(opts, [:prepare]))),
           :ok <- upgraded(dir, tag, opts),
           :ok <- committed(dir) do
        landed(root, dir, branch, base, tag, config, opts)
      end

    _ = Git.run(root, ["worktree", "remove", "--force", dir])
    outcome(root, tag, branch, result)
  end

  defp created({:ok, _}), do: :ok
  defp created(:ok), do: :ok
  defp created({:error, reason}), do: {:red, "worktree", inspect(reason, limit: 20)}

  defp upgraded(dir, tag, opts) do
    upgrade = opts[:upgrade] || (&upgrade/2)

    case upgrade.(dir, tag) do
      {_out, 0} -> :ok
      {out, _status} -> {:red, failed_step(out), out}
    end
  end

  # coding-loop/FR-10315: the upgrade builds the worktree in its own _build, never the watch's.
  defp upgrade(dir, tag),
    do:
      System.cmd("mix", ["lagrange.upgrade", tag, "--json"],
        cd: dir,
        env: [{"MIX_BUILD_ROOT", nil}, {"MIX_BUILD_PATH", nil}],
        stderr_to_stdout: true
      )

  defp failed_step(out) do
    out
    |> String.split("\n", trim: true)
    |> Enum.reverse()
    |> Enum.find_value("lagrange.upgrade", fn line ->
      with {:ok, %{"steps" => steps}} <- JSON.decode(line),
           %{"step" => step} <- Enum.find(steps, &(&1["result"] == "failed")) do
        step
      else
        _ -> nil
      end
    end)
  end

  defp committed(dir) do
    file = Path.join(dir, @message)
    message = with {:ok, text} <- File.read(file), do: String.trim(text)
    File.rm(file)
    message = if is_binary(message) and message != "", do: message, else: "Move the Lagrange pin"
    Git.run!(dir, ["add", "-A"])

    case Git.run(dir, ["commit", "-q", "--no-verify", "-m", message], env: Git.runner_env()) do
      {:ok, _} -> :ok
      {:error, {_, out}} -> {:red, "commit", out}
    end
  end

  defp landed(root, dir, branch, base, tag, config, opts) do
    grade =
      opts[:grade] ||
        fn wt -> Gate.check(wt, config[:finish_gate] || "precommit", base, env: []) end

    case Land.queued(root, dir, branch, Land.branch_of(root, base),
           subject: "Move the Lagrange pin to #{tag}",
           grade: grade,
           push: config[:push] == true and base == "main"
         ) do
      {:ok, merge} ->
        {:ok, merge}

      {:error, :gate, [finding | _] = findings} ->
        {:red, finding.step, Enum.map_join(findings, "\n", &"#{&1.step}: #{&1.message}")}

      {:error, kind, detail} ->
        {:red, Atom.to_string(kind), inspect(detail, limit: 20)}
    end
  end

  defp outcome(root, tag, branch, {:ok, merge}) do
    _ = Git.run(root, ["branch", "-D", branch])
    event(root, %{"tag" => tag, "outcome" => "landed", "merge" => merge})
    Inbox.close(root, "pin-bump:" <> tag)
    {:landed, %{tag: tag, merge: merge}}
  end

  defp outcome(root, tag, branch, {:red, step, out}) do
    output = out |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")
    data = %{"tag" => tag, "outcome" => "failed", "step" => step, "output" => output}
    event(root, data)

    Inbox.open(root, %{
      kind: "question",
      addressee: "orchestrator",
      reason:
        "moving the Lagrange pin to #{tag} failed at #{step}; the pin stays. Fix the product " <>
          "or Lagrange, then run mix lagrange.upgrade #{tag} by hand",
      evidence: "git log #{branch}",
      key: "pin-bump:" <> tag,
      data: data
    })

    {:failed, %{tag: tag, step: step}}
  end

  defp event(root, data),
    do: Ash.create!(Event, %{repo_root: root, kind: "pin_bump", data: data}, action: :record)
end
