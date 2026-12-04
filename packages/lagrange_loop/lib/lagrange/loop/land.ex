defmodule Lagrange.Loop.Land do
  @moduledoc """
  Lands a branch on the base one at a time (`coding-loop/FR-032`): rebase
  on the base head OLD, grade the rebased head with the finish gate, make
  one `--no-ff` merge commit M naming the change, and move the base from
  OLD to M in one compare-and-swap, `git update-ref refs/heads/BASE M OLD`
  or `git merge --ff-only M` in a checkout that has the base. A lost swap
  rebases and grades again. With `push: :main_and_green` (or `true`) the
  base follows the fetched `origin` first, and M goes to `origin`'s `main`
  and `green` in one atomic push leased on OLD and the fetched `green`
  before the swap; `push: :main` sends `main` alone (`coding-loop/FR-600`).
  A pushing landing whose M's tree is not the graded head's pushes nothing.
  A refused lease is a moved base. A push goes only to a mirror on this
  machine (`coding-loop/FR-685`): an `origin` whose push URL is not a local
  path fails the landing at step `push` before any fetch. A conflict, a red
  gate, a refused push or a checkout whose uncommitted files block the
  fast-forward leaves the base unchanged.
  `queued/5` lands through the repository's one land queue
  (`coding-loop/FR-155`), taking its turn after the entries queued before it.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.Hold

  require Ash.Query

  @attempts 5
  @queue_poll_ms 1_000
  @pushing [true, :main, :main_and_green]

  @typedoc "What a landing pushes: nothing, `main` alone, or `main` and `green` (`true`)."
  @type push() :: nil | false | true | :main | :main_and_green

  @doc """
  Lands `branch`, checked out in `worktree` of `root`, on the local
  branch `base`. Options: `:subject` (the merge's subject), `:body`,
  `:grade` (`fn worktree -> check end`, a map with `:passed` and
  `:findings`; default passes), `:merged` (`fn worktree -> :ok | {:error, :gate,
  findings} end`, run on the rebased head before the grade, `coding-loop/FR-1543`),
  `:attempts`, `:push`. `{:ok, m}`, or
  `{:error, :conflict | :gate | :checkout | :push | :tree, detail}` with the base
  unchanged and the worktree back on `branch`.
  """
  @spec land(Path.t(), Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, atom(), term()}
  def land(root, worktree, branch, base, opts \\ []) do
    grade = Keyword.get(opts, :grade, fn _ -> %{passed: true, findings: []} end)

    with :ok <- if(opts[:push] in @pushing, do: mirror(root), else: :ok),
         :ok <- merge_message(opts) do
      attempt(root, worktree, branch, base, grade, opts, Keyword.get(opts, :attempts, @attempts))
    end
  end

  @doc """
  `:ok`, or `{:error, :hold, detail}` naming the active hold `landing:REPO`
  that a red main placed on `root`'s repository (`coding-loop/FR-1959`).
  REPO is the name of `origin`'s mirror without `.git`, else of `root`. A
  hotfix whose `hotfix` names that hold lands past it.
  """
  @spec held(Path.t(), String.t() | nil) :: :ok | {:error, :hold, String.t()}
  def held(root, hotfix \\ nil) do
    target = "landing:" <> repo_name(root)

    case Hold
         |> Ash.Query.for_read(:active)
         |> Ash.Query.filter(target == ^target)
         |> Ash.read!() do
      [] ->
        :ok

      _ when hotfix == target ->
        :ok

      [hold | _] ->
        {:error, :hold,
         "landings on #{target} are held by #{hold.by}: #{hold.reason}; " <>
           "it lifts on #{hold.lifts}, or a hotfix names #{target}"}
    end
  end

  defp repo_name(root) do
    case Git.run(root, ["remote", "get-url", "origin"]) do
      {:ok, url} when url != "" -> url |> Path.basename() |> Path.rootname(".git")
      _ -> Path.basename(root)
    end
  end

  @doc """
  `:ok` when `origin`'s push URL names a path on this machine, an absolute
  path or a `file://` URL: the host's mirror (`coding-loop/FR-685`).
  Otherwise `{:error, :push, detail}` naming the URL; a loop never pushes
  there.
  """
  @spec mirror(Path.t()) :: :ok | {:error, :push, String.t()}
  def mirror(root) do
    case Git.run(root, ["remote", "get-url", "--push", "origin"]) do
      {:ok, url} ->
        if String.starts_with?(url, ["/", "file://"]),
          do: :ok,
          else:
            {:error, :push,
             "origin's push URL #{url} is not a path on this machine; " <>
               "a loop pushes only to the mirror on its host"}

      {:error, {_, out}} ->
        {:error, :push, "origin has no push URL: " <> String.trim(out)}
    end
  end

  @doc """
  Lands `branch` as `land/5` does, through the repository's one land queue
  (`coding-loop/FR-155`): queues it as its owner, waits for the lander lock,
  lands the entries queued before it by the lander's steps (option
  `:steps`, the step runner of `Gatehouse.OpenSpec.Land.run/2`), then lands
  `branch` by `land/5` with `opts` under the same lock. `land/5`'s result,
  `{:error, :queue, detail}` when the branch could not be queued or an
  entry before it stopped the queue, or `held/2`'s error before it queues,
  past which only `opts[:hotfix]` naming the hold lands.
  """
  @spec queued(Path.t(), Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, atom(), term()}
  def queued(root, worktree, branch, base, opts \\ []) do
    with :ok <- held(root, opts[:hotfix]),
         {:ok, _entry} <-
           Queue.enqueue(worktree, branch, change: opts[:subject], lane: worktree, owner: true) do
      own = %{branch => fn _entry -> land(root, worktree, branch, base, opts) end}
      turn(root, branch, own: own, wait: true, base: base, steps: opts[:steps])
    else
      {:error, :hold, _} = held -> held
      {:error, message} -> {:error, :queue, message}
    end
  end

  # A run that ended at another live owner's entry, or at an entry whose
  # proof found no seat yet (`coding-loop/FR-682`), leaves this branch
  # queued: wait for the next turn. One that ended at a failed entry stops here and
  # takes this branch out of the queue, so no lander waits on it.
  defp turn(root, branch, run_opts) do
    {status, outcomes} = Queue.run(root, run_opts)

    case Enum.find(outcomes, &(&1["branch"] == branch)) do
      %{result: result} ->
        result

      nil ->
        if status in [:ok, :waiting] and Enum.any?(Queue.queue(root), &(&1["branch"] == branch)) do
          Process.sleep(@queue_poll_ms)
          turn(root, branch, run_opts)
        else
          :ok = Queue.dequeue(root, branch)
          {:error, :queue, List.last(outcomes)}
        end
    end
  end

  @doc """
  The local branch a base ref names: `origin/main` gives `main`, `develop`
  gives `develop`. A remote base with no local branch gets one at its head.
  """
  @spec branch_of(Path.t(), String.t()) :: String.t()
  def branch_of(root, base) do
    if local?(root, base) do
      base
    else
      case String.split(base, "/", parts: 2) do
        [_remote, name] ->
          _ = local?(root, name) or Git.run(root, ["branch", "-q", name, base])
          name

        [name] ->
          name
      end
    end
  end

  defp local?(root, name),
    do: match?({:ok, _}, Git.run(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> name]))

  defp attempt(_root, _worktree, _branch, base, _grade, _opts, 0),
    do: {:error, :conflict, "the base #{base} kept moving; no swap held"}

  defp attempt(root, worktree, branch, base, grade, opts, left) do
    with :ok <- follow(root, base, opts[:push]),
         old = Git.run!(root, ["rev-parse", "refs/heads/" <> base]),
         :ok <- rebase(worktree, old),
         :ok <- messages(worktree, old),
         :ok <- merged(worktree, opts[:merged]),
         :ok <- graded(worktree, grade),
         {:ok, m} <- merge(worktree, branch, old, opts),
         :ok <- graded_tree(worktree, branch, m, opts[:push]) do
      case publish(root, base, m, old, opts[:push]) do
        :ok ->
          Git.run!(worktree, ["switch", "-q", branch])
          {:ok, m}

        :moved ->
          Git.run!(worktree, ["switch", "-q", branch])
          attempt(root, worktree, branch, base, grade, opts, left - 1)

        {:error, kind, detail} ->
          Git.run!(worktree, ["switch", "-q", branch])
          {:error, kind, detail}
      end
    else
      {:error, kind, detail} ->
        _ = Git.run(worktree, ["switch", "-q", branch])
        {:error, kind, detail}
    end
  end

  @doc """
  With a pushing `push` (`true`, `:main` or `:main_and_green`), fetches
  `origin` and moves the local `base` onto `origin`'s when it differs;
  `:ok`, or the error of a checkout that blocks the move.
  """
  @spec follow(Path.t(), String.t(), push()) :: :ok | {:error, atom(), term()}
  def follow(root, base, push) when push in @pushing do
    _ = Git.run(root, ["fetch", "-q", "origin"])
    old = Git.run!(root, ["rev-parse", "refs/heads/" <> base])

    case Git.commit(root, "refs/remotes/origin/" <> base) do
      nil -> :ok
      ^old -> :ok
      fetched -> with :moved <- swap(root, base, fetched, old), do: :ok
    end
  end

  def follow(_root, _base, _push), do: :ok

  defp graded_tree(worktree, branch, m, push) when push in @pushing do
    merged = Git.run!(worktree, ["rev-parse", m <> "^{tree}"])
    graded = Git.run!(worktree, ["rev-parse", branch <> "^{tree}"])

    if merged == graded,
      do: :ok,
      else: {:error, :tree, %{merge: merged, graded: graded}}
  end

  defp graded_tree(_worktree, _branch, _m, _push), do: :ok

  defp publish(root, base, m, old, push) when push in @pushing do
    green? = push != :main

    leases =
      ["--force-with-lease=refs/heads/#{base}:#{old}"] ++
        for green <- [Git.commit(root, "refs/remotes/origin/green")],
            green? and green != nil,
            do: "--force-with-lease=refs/heads/green:#{green}"

    refspecs = ["#{m}:refs/heads/#{base}" | if(green?, do: ["#{m}:refs/heads/green"], else: [])]

    case Git.run(root, ["push", "-q", "--atomic" | leases] ++ ["origin" | refspecs]) do
      {:ok, _} ->
        with :moved <- swap(root, base, m, old), do: :ok

      {:error, {_, out}} ->
        _ = Git.run(root, ["fetch", "-q", "origin"])

        if Git.commit(root, "refs/remotes/origin/" <> base) == old,
          do: {:error, :conflict, %{files: [], output: out}},
          else: :moved
    end
  end

  defp publish(root, base, m, old, _), do: swap(root, base, m, old)

  defp rebase(worktree, old) do
    case Git.run(worktree, ["merge-base", "--is-ancestor", old, "HEAD"]) do
      {:ok, _} -> :ok
      {:error, _} -> replay(worktree, old)
    end
  end

  defp replay(worktree, old) do
    case Git.run(worktree, ["rebase", "-q", old], env: Git.runner_env()) do
      {:ok, _} ->
        :ok

      {:error, {_, out}} ->
        files =
          Git.run!(worktree, ["diff", "--name-only", "--diff-filter=U"])
          |> String.split("\n", trim: true)

        _ = Git.run(worktree, ["rebase", "--abort"])
        {:error, :conflict, %{files: files, output: out}}
    end
  end

  # `verification/FR-1426`: commit messages are English on every landing path. The commits
  # `old..HEAD` of the rebased branch, merges and fixups included, are judged before the
  # gate, and a refusal names the sha and the line, as a gate finding.
  defp messages(worktree, old) do
    case Gatehouse.MessageCheck.range(worktree, old <> "..HEAD") do
      :ok -> :ok
      {:error, {:git, _} = found} -> {:error, :gate, [message_finding(nil, found)]}
      {:error, found} -> {:error, :gate, Enum.map(found, &message_finding(&1.line, &1))}
    end
  end

  defp merge_message(opts) do
    text = Enum.join(Enum.reject([opts[:subject], opts[:body]], &is_nil/1), "\n\n")

    case Gatehouse.MessageCheck.text(text) do
      :ok ->
        :ok

      {:error, [%{line: line} | _]} ->
        {:error, :gate,
         [
           message_finding(
             line,
             "the landing's merge message holds Cyrillic on line #{line}; write it in English"
           )
         ]}
    end
  end

  defp message_finding(line, %{} = found),
    do: message_finding(line, Gatehouse.MessageCheck.format([found]))

  defp message_finding(line, {:git, _} = found),
    do: message_finding(line, Gatehouse.MessageCheck.format(found))

  defp message_finding(line, message) when is_binary(message),
    do: %{step: "messages", file: nil, line: line, message: message, fix: nil, blocking: true}

  defp merged(_worktree, nil), do: :ok
  defp merged(worktree, merged), do: merged.(worktree)

  defp graded(worktree, grade) do
    case grade.(worktree) do
      %{passed: true} -> :ok
      check -> {:error, :gate, check.findings}
    end
  end

  defp merge(worktree, branch, old, opts) do
    subject = opts[:subject] || "Land #{branch}"
    message = if body = opts[:body], do: subject <> "\n\n" <> body, else: subject
    Git.run!(worktree, ["switch", "-q", "--detach", old])

    case Git.run(worktree, ["merge", "-q", "--no-ff", "--no-edit", "-m", message, branch],
           env: Git.runner_env()
         ) do
      {:ok, _} ->
        {:ok, Git.run!(worktree, ["rev-parse", "HEAD"])}

      {:error, {_, out}} ->
        _ = Git.run(worktree, ["merge", "--abort"])
        {:error, :conflict, %{files: [], output: out}}
    end
  end

  defp swap(root, base, m, old) do
    case checkout_of(root, base) do
      nil ->
        case Git.run(root, ["update-ref", "refs/heads/" <> base, m, old]) do
          {:ok, _} -> :ok
          {:error, _} -> :moved
        end

      checkout ->
        cond do
          Git.run!(checkout, ["rev-parse", "HEAD"]) != old ->
            :moved

          true ->
            case Git.run(checkout, ["merge", "-q", "--ff-only", m], env: Git.runner_env()) do
              {:ok, _} ->
                :ok

              {:error, {_, out}} ->
                {:error, :checkout,
                 %{checkout: checkout, files: Git.changed(checkout), output: out}}
            end
        end
    end
  end

  @doc "The checkout of `root`'s repository that has `base` checked out, or nil."
  @spec checkout_of(Path.t(), String.t()) :: Path.t() | nil
  def checkout_of(root, base) do
    root
    |> Git.run!(["worktree", "list", "--porcelain"])
    |> String.split("\n\n", trim: true)
    |> Enum.find_value(fn block ->
      lines = String.split(block, "\n")

      if ("branch refs/heads/" <> base) in lines do
        Enum.find_value(lines, fn
          "worktree " <> path -> path
          _ -> nil
        end)
      end
    end)
  end
end
