defmodule Lagrange.Loop.CodeFollow do
  @moduledoc """
  The watch's follow of the loop's own code (`coding-loop/FR-966`): when
  the land log holds a landed commit the checkout lacks, the followed
  branch holds it and its diff touches `loop: [code_paths:]`, and no turn
  runs in the loop's units, the clean checkout is fast-forwarded to the
  followed branch, compiled, and the watch's unit restarted from a
  transient `systemd-run --user` unit. One `code_follow` event records the
  old and new head, the seconds and the result. A dirty or diverged
  checkout, a failed compile or a failed restart opens one item
  `code-follow:PATH`; a failed compile moves the checkout back and is not
  tried again at the same followed head. A failed restart keeps its item and
  is tried again at each tick until one succeeds (`coding-loop/FR-10318`); the
  restarted unit is the one the watch runs in.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.{Git, HostProfile, Inbox, ServiceUnit, Watch}
  alias Lagrange.Loop.Store.{Event, Loop}

  @green "refs/remotes/origin/green"
  @log_window 500
  @tail_lines 20

  @doc """
  The branch the checkout at `root` follows: `origin/green` when the
  repository has it, else `base`.
  """
  @spec followed(Path.t(), String.t()) :: String.t()
  def followed(root, base) do
    if Git.commit(root, @green), do: "origin/green", else: base
  end

  @doc """
  The follow step of one watch tick. Options: `:units` (a module with
  `turns(root, opts)`, the live turns of the loop's units, and
  `run(argv, opts)`, `systemd-run` with `argv`; default the user manager),
  `:compile` (the compile argv, default `mix compile` with the watch's mix,
  `ServiceUnit.mix/1` of `:elixir_lib`, `coding-loop/FR-2358`), `:unit` (the
  unit restarted, default the one this process runs in, else the checkout's)
  and `:path`. Returns `:idle`, `:waiting`, `:held`, `:failed` or `:restarted`.
  """
  @spec tick(Path.t(), keyword(), String.t(), keyword()) ::
          :idle | :waiting | :held | :failed | :restarted
  def tick(root, config, base, opts \\ []) do
    paths = config[:code_paths] || []
    branch = followed(root, base)
    head = Git.commit(root, "HEAD")
    target = Git.commit(root, branch)

    cond do
      paths == [] or head == nil or target == nil -> :idle
      head == target -> unrestarted(root, config, {branch, head}, opts)
      not landed?(root, head, target, paths) -> :idle
      true -> follow(root, config, {branch, head, target}, opts)
    end
  end

  # coding-loop/FR-10318: a checkout moved to its head whose restart failed restarts at the next tick.
  defp unrestarted(root, config, {branch, head}, opts) do
    case last(root) do
      %{data: %{"new" => ^head, "old" => old, "result" => "restart_failed"}} ->
        restart(root, config, {branch, old, head}, System.monotonic_time(:millisecond), opts)

      _ ->
        :idle
    end
  end

  defp follow(root, config, {branch, head, target}, opts) do
    cond do
      (dirty = dirty(root)) != [] ->
        hold(root, config, "has uncommitted changes (#{Enum.join(dirty, ", ")})", branch)

      not ancestor?(root, head, target) ->
        ahead = count(root, target <> ".." <> head)

        hold(
          root,
          config,
          "is #{ahead} commits ahead of #{branch}, not an ancestor of it; land or drop them, then the next tick follows",
          branch
        )

      failed_at?(root, target) ->
        :held

      turns(root, opts) > 0 ->
        :waiting

      true ->
        move(root, config, {branch, head, target}, opts)
    end
  end

  defp move(root, config, {branch, head, target}, opts) do
    started = System.monotonic_time(:millisecond)

    case Git.run(root, ["merge", "-q", "--ff-only", target]) do
      {:ok, _} ->
        compiled(root, config, {branch, head, target}, started, opts)

      {:error, {status, out}} ->
        hold(
          root,
          config,
          "refused the fast-forward (git exited #{status}): #{tail(out)}",
          branch
        )
    end
  end

  defp compiled(root, config, {branch, head, target}, started, opts) do
    case compile(root, opts) do
      {_, 0} ->
        restart(root, config, {branch, head, target}, started, opts)

      {out, status} ->
        _ = Git.run(root, ["reset", "-q", "--keep", head])
        record(root, head, target, started, "compile_failed")

        alert(
          root,
          config,
          "compile at #{short(target)} of #{branch} exited #{status}; the checkout stays at #{short(head)}:\n" <>
            tail(out)
        )

        :failed
    end
  end

  defp restart(root, config, {branch, head, target}, started, opts) do
    unit =
      (opts[:unit] || ServiceUnit.own() || ServiceUnit.name(%HostProfile{checkout: root})) <>
        ".service"

    key = :crypto.hash(:sha256, root) |> Base.encode16(case: :lower) |> binary_part(0, 8)

    argv =
      ["--user", "--unit", "lagrange-follow-" <> key, "--collect", "--", "sh", "-c"] ++
        ["systemctl --user daemon-reload && systemctl --user restart \"$1\"", "sh", unit]

    case run(argv, opts) do
      {_, 0} ->
        record(root, head, target, started, "restarted")
        Inbox.close(root, key(root))
        :restarted

      {out, status} ->
        record(root, head, target, started, "restart_failed")

        alert(
          root,
          config,
          "the checkout is at #{short(target)} of #{branch}, but systemd-run of the restart of #{unit} exited #{status}:\n" <>
            tail(out)
        )

        :failed
    end
  end

  defp landed?(root, head, target, paths) do
    root
    |> Store.dir()
    |> Store.outcomes(@log_window)
    |> Enum.any?(fn
      %{"outcome" => "landed", "merge" => merge} when is_binary(merge) ->
        not ancestor?(root, merge, head) and ancestor?(root, merge, target) and
          touches?(root, merge, paths)

      _ ->
        false
    end)
  end

  defp touches?(root, merge, paths) do
    globs = Enum.map(paths, &(":(glob)" <> &1))

    case Git.run(root, ["diff", "--name-only", merge <> "^1", merge, "--" | globs]) do
      {:ok, out} -> out != ""
      {:error, _} -> false
    end
  end

  defp ancestor?(root, a, b),
    do: match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", a, b]))

  defp count(root, range) do
    case Git.run(root, ["rev-list", "--count", range]) do
      {:ok, n} -> String.to_integer(n)
      {:error, _} -> 0
    end
  end

  defp dirty(root) do
    case Git.run(root, ["status", "--porcelain", "--untracked-files=no"], trim: false) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> Enum.map(&String.slice(&1, 3..-1//1))
      {:error, {_, out}} -> [String.trim(out)]
    end
  end

  defp failed_at?(root, target),
    do: match?(%{data: %{"new" => ^target, "result" => "compile_failed"}}, last(root))

  defp last(root) do
    Event
    |> Ash.Query.for_read(:last_of_kind, %{repo_root: root, kind: "code_follow"})
    |> Ash.read_one!()
  end

  defp turns(root, opts) do
    case opts[:units] do
      nil ->
        path = path(opts)

        Loop
        |> Ash.Query.for_read(:live, %{repo_root: root})
        |> Ash.Query.filter(not is_nil(owner))
        |> Ash.read!()
        |> Enum.map(& &1.owner)
        |> alive_count(path)

      units ->
        units.turns(root, opts)
    end
  end

  defp alive_count(owners, path), do: Enum.count(owners, &Watch.alive?(&1, path))

  defp run(argv, opts) do
    case opts[:units] do
      nil ->
        case :os.find_executable(~c"systemd-run", String.to_charlist(path(opts))) do
          false ->
            {"no systemd-run on PATH", 127}

          exe ->
            Lagrange.Loop.Spawn.cmd(List.to_string(exe), argv,
              stderr_to_stdout: true,
              deadline: 60_000
            )
        end

      units ->
        units.run(argv, opts)
    end
  end

  defp compile(root, opts) do
    case opts[:compile] || ServiceUnit.mix(opts[:elixir_lib] || to_string(:code.lib_dir(:elixir))) do
      {:ok, mix} ->
        Lagrange.Loop.Spawn.cmd(mix, ["compile"],
          cd: root,
          inherit: Lagrange.Loop.Spawn.scrubbed(),
          stderr_to_stdout: true,
          deadline: 3_600_000
        )

      {:error, reason} ->
        {reason, 127}

      [exe | args] ->
        Lagrange.Loop.Spawn.cmd(exe, args,
          cd: root,
          inherit: Lagrange.Loop.Spawn.scrubbed(),
          stderr_to_stdout: true,
          deadline: 3_600_000
        )
    end
  rescue
    error -> {Exception.message(error), 127}
  end

  defp hold(root, config, state, branch) do
    alert(root, config, "the loop checkout #{root} #{state}; it is not moved onto #{branch}")
    :held
  end

  defp alert(root, config, reason) do
    key = key(root)

    Inbox.alert(root, config, %{
      kind: "code_follow",
      addressee: "orchestrator",
      reason: reason,
      evidence: "the land log and the code_follow events of #{root}",
      key: key
    })

    Inbox.revise(root, key, reason)
  end

  defp record(root, old, new, started, result) do
    seconds = div(System.monotonic_time(:millisecond) - started, 1_000)

    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "code_follow",
        data: %{"old" => old, "new" => new, "seconds" => seconds, "result" => result}
      },
      action: :record
    )
  end

  defp key(root), do: "code-follow:" <> root
  defp path(opts), do: opts[:path] || Lagrange.Env.get("PATH", "")
  defp short(sha), do: String.slice(sha, 0, 9)

  defp tail(out) do
    out |> String.split("\n", trim: true) |> Enum.take(-@tail_lines) |> Enum.join("\n")
  end
end
