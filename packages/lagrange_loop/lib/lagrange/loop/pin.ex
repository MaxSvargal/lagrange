defmodule Lagrange.Loop.Pin do
  @moduledoc """
  Settings and code from one commit (`coding-loop/FR-319`, `FR-569`). A base
  commit whose `mix.lock` pins other Lagrange code than the watch's BEAM runs,
  or differs otherwise, is not taken before its build is made beside the
  running one (`Lagrange.Loop.NextBuild`, `coding-loop/FR-741`): the watch
  ticks on its old commit meanwhile, then moves the checkout, swaps the build
  in and exits 75 so its service starts it on the new code, keeping one
  `pin:<branch>` item for another pin. A checkout whose `mix.lock` pins other
  code than the BEAM runs, whoever moved it, does the same without the move
  (`coding-loop/FR-1940`), and one whose commit alone is not built swaps the
  build in with no restart (`coding-loop/FR-742`). A build that fails leaves
  everything as it was with one `deps:<checkout>` item. Settings the running
  code rejects are one reason and the pin's item. A checkout off its local
  base branch is first checked out on it when clean, else the tick holds with
  the item; a restart onto the same two pins as the last one holds with the
  item instead of exiting (`coding-loop/FR-2258`).
  A watch on a runtime copy (`Lagrange.Loop.Runtime.copy/2`) switches it too
  (`Lagrange.Loop.Runtime.switch/2`) before it exits; one on the runtime its
  host row declares (`Runtime.declared?/2`) is never apart from the pin.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, Inbox, NextBuild, Runtime, ServiceUnit}

  @doc "The git ref of `dep` the `mix.lock` text `lock` pins; `nil` when it pins none."
  @spec of(String.t() | nil, String.t()) :: String.t() | nil
  def of(lock, dep \\ "lagrange") do
    case git(lock, dep) do
      {_url, sha} -> sha
      nil -> nil
    end
  end

  @doc "The URL and git ref of `dep` in the `mix.lock` text `lock`; `nil` when it pins none."
  @spec git(String.t() | nil, String.t()) :: {String.t(), String.t()} | nil
  def git(nil, _dep), do: nil

  def git(lock, dep) do
    case Regex.run(~r/"#{Regex.escape(dep)}": \{:git, "([^"]*)", "([0-9a-f]+)"/, lock) do
      [_, url, sha] -> {url, sha}
      nil -> nil
    end
  end

  @doc """
  The Lagrange commit this BEAM runs: the `:pin` option, else the commit its
  code was compiled from (`Lagrange.Loop.Build.commit/0`, `coding-loop/FR-10316`),
  else, for code compiled outside git, `root`'s `mix.lock`.
  """
  @spec running(Path.t(), keyword()) :: String.t() | nil
  def running(root, opts) do
    Keyword.get_lazy(opts, :pin, fn ->
      Lagrange.Loop.Build.commit(fn ->
        root |> Path.join("mix.lock") |> File.read() |> lock() |> of()
      end)
    end)
  end

  defp lock({:ok, text}), do: text
  defp lock(_), do: nil

  @doc """
  Moves `root`'s base `base` by `pending` (`Git.pending/2`): `{:ok,
  result}` with `Git.advance/3`'s result when the commit it moves to has
  the base's `mix.lock`. A commit with another one waits for its build
  (`NextBuild.want/3`, which takes `opts`): `{:ok, :waits}`, with the
  `deps:` item when it could not be made. Once it is made
  the base moves to it, the build is swapped in, a runtime copy switched
  (`Runtime.switch/2`), and the watch exits `{:shutdown, 75}`; a failed switch
  puts all three back. A checkout at another pin, lock or commit than the one
  built is brought to its own build likewise, without the move, and exits only
  for another pin or lock.
  """
  @spec advance(Path.t(), String.t(), term(), keyword()) :: {:ok, term()} | {:held, tuple()}
  def advance(root, base, pending, opts) do
    with :ok <- on_base(root, base) do
      case moves_lock(root, base, pending) do
        nil ->
          result = Git.advance(root, base, pending)
          head = Git.commit(root, "HEAD")

          if NextBuild.behind?(root) or apart?(root, head, opts),
            do: bring(root, base, nil, head, result, opts),
            else: made(root, result)

        up ->
          bring(root, base, pending, up, :waits, opts)
      end
    end
  end

  # The commit `pending` moves the base to when its mix.lock is not the base's.
  defp moves_lock(root, base, {:behind, _upstream, up}) do
    if lock_at(root, up) != lock_at(root, "refs/heads/" <> base), do: up
  end

  defp moves_lock(_root, _base, _pending), do: nil

  defp lock_at(root, commit), do: lock(Git.run(root, ["show", commit <> ":mix.lock"]))

  # coding-loop/FR-2258: a runtime the host row declares is not compared with the pin.
  defp apart?(root, commit, opts),
    do:
      of(lock_at(root, commit)) not in [nil, running(root, opts)] and
        not Runtime.declared?(root, opts[:runtime] || [])

  # coding-loop/FR-741: `target`'s build, made beside the running watch, then switched to.
  defp bring(root, base, pending, target, result, opts) do
    pins = %{"checkout" => of(lock_at(root, target)), "running" => running(root, opts)}

    if apart?(root, target, opts) and restarted?(root, base, pins) do
      stood(root, base, target, pins)
    else
      case NextBuild.want(root, target, opts) do
        {:ready, commit} -> switch(root, base, pending, commit, result, opts)
        :preparing -> {:ok, result}
        {:error, out} -> failed(root, target, out, result)
      end
    end
  end

  defp switch(root, base, pending, commit, result, opts) do
    old = Git.commit(root, "refs/heads/" <> base)
    restart? = pending != nil or NextBuild.refetch?(root) or apart?(root, commit, opts)
    if pending, do: Git.advance(root, base, put_elem(pending, 2, commit))
    NextBuild.swap(root)

    switched =
      cond do
        pending && Git.commit(root, "HEAD") != commit ->
          {:error, "the checkout did not move to #{short(commit)}"}

        restart? and Runtime.runs_copy?(root, opts[:runtime] || []) ->
          Runtime.switch(root, opts[:runtime] || [])

        true ->
          :ok
      end

    case switched do
      :ok when restart? ->
        restart(root, base, commit, opts)

      :ok ->
        made(root, result)

      {:error, out} ->
        NextBuild.swap(root)
        if pending, do: Git.rewind(root, base, old)
        failed(root, commit, out, result)
    end
  end

  defp made(root, result) do
    Inbox.close(root, NextBuild.key(root))
    {:ok, result}
  end

  # One item names why the next build is not there; the watch goes on with the one it runs.
  defp failed(root, commit, out, result) do
    reason =
      "the build of #{short(commit)} for the checkout #{root} failed; the watch runs on its " <>
        "old build and tries again:\n" <> tail(out)

    Inbox.alert(root, config(root), %{
      kind: "pin",
      addressee: "orchestrator",
      reason: reason,
      evidence: "mix deps.get and mix compile in #{NextBuild.dir(root)}",
      key: NextBuild.key(root)
    })

    Inbox.revise(root, NextBuild.key(root), reason)
    {:ok, result}
  end

  # coding-loop/FR-2258: a checkout off its local base branch goes back on it when clean, else holds.
  defp on_base(root, base) do
    with sha when is_binary(sha) <- Git.commit(root, "refs/heads/" <> base),
         head when head != {:ok, base} <- Git.run(root, ["symbolic-ref", "-q", "--short", "HEAD"]) do
      at = "the watch checkout #{root} is at #{short(Git.commit(root, "HEAD"))}, off #{base}"

      result =
        if Git.run(root, ["status", "--porcelain", "--untracked-files=no"]) == {:ok, ""},
          do: Git.run(root, ["checkout", "-q", base]),
          else: {:error, {1, "it has uncommitted changes"}}

      case result do
        {:ok, _} ->
          :ok

        {:error, {_, out}} ->
          reason =
            "#{at}, and is not put back on #{base}: #{tail(out)}; the watch holds until the " <>
              "checkout is on #{base}"

          item(root, base, reason, config(root))
          {:held, {"HEAD", reason}}
      end
    else
      _ -> :ok
    end
  end

  defp short(nil), do: "none"
  defp short(sha), do: String.slice(sha, 0, 12)

  @doc """
  Runs `fun`, a read of the product's settings: `{:ok, value}`, or, when
  the running code rejects them with any exception, the
  `pin:<base>` item, the `settings-unreadable:<repo>` alert naming the
  base's commit (`coding-loop/FR-10243`) and
  `{:held, {".gatehouse.exs", reason}}`.
  """
  @spec settings(Path.t(), String.t(), (-> value)) :: {:ok, value} | {:held, tuple()}
        when value: term()
  def settings(root, base, fun) do
    {:ok, fun.()}
  rescue
    e ->
      reason =
        "the loop settings on #{base} are not readable by the running code: " <>
          Exception.message(e)

      item(root, base, reason, [])
      unreadable(root, base, reason)
      {:held, {".gatehouse.exs", reason}}
  end

  @doc "Closes the `pin:` and `settings-unreadable:` items of `root`: the watch reads its settings with its own code."
  @spec settled(Path.t()) :: :ok
  def settled(root) do
    Inbox.close(root, "pin:")
    Inbox.close(root, unreadable_key(root))
  end

  defp unreadable_key(root),
    do: "settings-unreadable:" <> Lagrange.Loop.Steward.Repository.name(root)

  defp unreadable(root, base, reason) do
    commit = Git.commit(root, "refs/heads/" <> base)
    text = "commit #{commit} on #{base}: " <> reason

    Inbox.alert(root, [], %{
      kind: "settings",
      addressee: "orchestrator",
      reason: text,
      evidence: ".gatehouse.exs at #{commit}",
      key: unreadable_key(root),
      data: %{"commit" => commit}
    })

    Inbox.revise(root, unreadable_key(root), text, %{"commit" => commit})
  end

  @doc "The decision of a tick `settings/3` or `advance/4` held: nothing starts, one reason waits."
  @spec held(Path.t(), {String.t(), String.t()}) :: map()
  def held(root, waiting) do
    %{
      start: [],
      plan: [],
      waiting: [waiting],
      commit: Git.commit(root, "HEAD") || "",
      loops: [],
      rows: [],
      view: nil,
      staging: nil
    }
  end

  # coding-loop/FR-2258: a restart onto the pins of the last one, still apart, holds instead.
  defp restarted?(root, base, pins),
    do: Enum.any?(Inbox.rows(root), &(&1.key == key(base) and &1.data == %{"restart" => pins}))

  defp stood(root, base, target, pins) do
    reason =
      "the last restart was onto the same pins (#{named(target, base, pins)}): it holds without " <>
        "restarting until the pins meet"

    Inbox.revise(root, key(base), reason, %{"restart" => pins})
    {:held, {"mix.lock", reason}}
  end

  defp restart(root, base, commit, opts) do
    pins = %{"checkout" => of(lock_at(root, commit)), "running" => running(root, opts)}
    Inbox.close(root, NextBuild.key(root))

    if apart?(root, commit, opts) do
      reason = named(commit, base, pins) <> ": its build is made and it restarts on the new pin"
      item(root, base, reason, config(root))
      Inbox.revise(root, key(base), reason, %{"restart" => pins})
    end

    exit({:shutdown, 75})
  end

  defp named(commit, base, %{"checkout" => pin, "running" => running}),
    do:
      "#{short(commit)} on #{base} pins Lagrange #{pin || "none"} and the watch runs " <>
        "#{running || "none"}"

  defp key(base), do: "pin:" <> base

  defp item(root, base, reason, config) do
    Inbox.alert(root, config, %{
      kind: "pin",
      addressee: "orchestrator",
      reason: reason,
      evidence: "mix.lock and .gatehouse.exs on #{base}",
      key: key(base)
    })

    Inbox.revise(root, key(base), reason)
  end

  defp config(root) do
    Config.load(root)
  rescue
    ArgumentError -> []
  end

  @doc """
  Runs `mix deps.get` in `root` with the watch's mix (`ServiceUnit.mix/1` of
  `elixir_lib`, `coding-loop/FR-2236`), never a `mix` found on `PATH`: `:ok`,
  or `{:error, output}`.
  """
  @spec deps_get(Path.t(), Path.t()) :: :ok | {:error, String.t()}
  def deps_get(root, elixir_lib \\ to_string(:code.lib_dir(:elixir))) do
    with {:ok, mix} <- ServiceUnit.mix(elixir_lib) do
      case Lagrange.Loop.Spawn.cmd(mix, ["deps.get"],
             cd: root,
             stderr_to_stdout: true,
             deadline: 3_600_000
           ) do
        {_, 0} -> :ok
        {out, _} -> {:error, out}
      end
    end
  rescue
    e in ErlangError -> {:error, Exception.message(e)}
  end

  @doc "The last ten lines of a command's output."
  @spec tail(String.t()) :: String.t()
  def tail(out), do: out |> String.split("\n", trim: true) |> Enum.take(-10) |> Enum.join("\n")
end
