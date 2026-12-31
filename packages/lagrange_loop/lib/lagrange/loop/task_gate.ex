defmodule Lagrange.Loop.TaskGate do
  @moduledoc """
  The per-task gate off the slot (`coding-loop/FR-2026`, `coding-loop/FR-2069`,
  `loop: [task_gate: :async]`, the default): `guards/2`, the cheap steps that stay in front of a task commit,
  and a worker that runs the full gate on a snapshot worktree of each task
  commit while the next turn codes. A verdict reaches the runner process as
  `{:task_gate, job, check}`; a queued job a newer one of its change replaced
  as `{:task_gate_superseded, job}`. The worker belongs to the process that
  called `submit/2` first and ends with it.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git

  @guards ~w(readonly test_integrity task_ledger)
  @gaming ~w(readonly test_integrity)
  @slice "prepush.slice"
  @worker {__MODULE__, :worker}
  @pending {__MODULE__, :pending}

  @doc """
  Runs the guard steps in `dir` with one `mix gatehouse.step NAME,NAME --format json`,
  so a task waits for one seat (`coding-loop/FR-12492`), under `opts[:env]` with `MIX_ENV=test`, so every guard reads one build (`testing/FR-9166`),
  and as `GATEHOUSE_ACTOR=agent`, so a guard blocks the agent work it judges (`coding-loop/FR-10390`).
  A step that blocks fails the check, and a blocked
  `readonly` or `test_integrity` marks it gaming. A step whose result cannot
  be read (a product without it, a crash) blocks nothing, and so does one that
  did not run because a step it needs failed (`coding-loop/FR-12491`).
  """
  @spec guards(Path.t(), keyword()) :: map()
  def guards(dir, opts) do
    env =
      (opts[:env] || [])
      |> List.keystore("MIX_ENV", 0, {"MIX_ENV", "test"})
      |> List.keystore("GATEHOUSE_ACTOR", 0, {"GATEHOUSE_ACTOR", "agent"})

    results = steps(dir, env)
    blocked = for {name, {:blocked, findings}} <- results, do: {name, findings}
    failing = Enum.map(blocked, &elem(&1, 0))

    %{
      passed: blocked == [],
      gaming: Enum.any?(failing, &(&1 in @gaming)),
      findings: Enum.flat_map(blocked, &elem(&1, 1)),
      failing: failing,
      environment: nil,
      unread: for({name, :unread} <- results, do: name)
    }
  end

  defp steps(dir, env) do
    names = Enum.join(@guards, ",")

    {out, _status} =
      Lagrange.Loop.Spawn.cmd("mix", ["gatehouse.step", names, "--format", "json"],
        deadline: 3_600_000,
        cd: dir,
        env: env,
        stderr_to_stdout: true
      )

    rows =
      for line <- String.split(out, "\n", trim: true),
          {:ok, %{"step" => name, "status" => _} = row} <- [JSON.decode(line)],
          into: %{},
          do: {name, row}

    for name <- @guards, do: {name, verdict(name, rows[name])}
  end

  defp verdict(_name, nil), do: :unread

  defp verdict(name, %{"status" => "blocked", "findings" => findings}) do
    if findings != [] and Enum.all?(findings, &skipped?/1),
      do: :unread,
      else: {:blocked, Enum.map(findings, &finding(name, &1))}
  end

  defp verdict(_name, _row), do: :passed

  # The row `Gatehouse.StepRun` writes for a step whose prerequisite failed.
  defp skipped?(%{"message" => "skipped: " <> _}), do: true
  defp skipped?(_finding), do: false

  defp finding(step, f) do
    %{
      step: step,
      file: f["file"],
      line: f["line"],
      message: f["message"] || f["rule"] || step,
      fix: f["fix"],
      owner: :agent
    }
  end

  @doc """
  Checks `sha` out detached in the snapshot worktree beside `worktree`
  (`.gate-NAME`), with a clone of the worktree's `_build` and `deps` and a
  link to its `node_modules`; the snapshot's path.
  """
  @spec snapshot(Path.t(), String.t()) :: Path.t()
  def snapshot(worktree, sha) do
    dir = Path.join(Path.dirname(worktree), ".gate-" <> Path.basename(worktree))

    if File.exists?(Path.join(dir, ".git")) do
      # A gate killed mid-checkout leaves its lock, and every later gate of the slot crashes on it.
      # The run's one worker is the only git here, so no live command owns it.
      Git.unlock(dir)
      Git.run!(dir, ["checkout", "-q", "--detach", "-f", sha])
      Git.run!(dir, ["clean", "-q", "-fd"])
    else
      File.rm_rf!(dir)
      Git.run(worktree, ["worktree", "prune"])
      Git.run!(worktree, ["worktree", "add", "-q", "--detach", dir, sha])
    end

    build = Path.join(dir, "_build")
    if not File.exists?(build), do: clone(Path.join(worktree, "_build"), build)

    deps = Path.join(worktree, "deps")

    if File.dir?(deps) do
      File.rm_rf!(Path.join(dir, "deps"))
      clone(deps, Path.join(dir, "deps"))
    end

    link(Path.join(worktree, "node_modules"), Path.join(dir, "node_modules"))

    dir
  end

  defp clone(from, to) do
    if File.dir?(from) do
      cp = :os.find_executable(~c"cp", String.to_charlist(Lagrange.Env.get("PATH", "")))

      Gatehouse.Clone.copy(from, to, cp: cp && to_string(cp))
    end
  end

  defp link(from, to) do
    if match?({:ok, %{type: :symlink}}, File.lstat(to)), do: File.rm!(to)
    if File.dir?(from) and not File.exists?(to), do: File.ln_s!(from, to)
  end

  @doc """
  The `:scope` of `Lagrange.Loop.Gate.check/4` that runs a task gate as the
  user scope unit `unit` in `#{@slice}`, below the coders' slice; `nil` where
  `systemd-run --user` cannot start a scope there.
  """
  @spec scope(String.t()) :: {String.t(), String.t(), String.t()} | nil
  def scope(unit) do
    with exe when is_binary(exe) <- System.find_executable("systemd-run"),
         true <- scopes?(exe) do
      {exe, unit, @slice}
    else
      _ -> nil
    end
  end

  defp scopes?(exe) do
    key = {__MODULE__, :scopes}

    case :persistent_term.get(key, nil) do
      nil ->
        {_, status} =
          Lagrange.Loop.Spawn.cmd(
            exe,
            ~w(--user --scope --quiet --collect --slice=#{@slice} true),
            deadline: 30_000,
            stderr_to_stdout: true
          )

        :persistent_term.put(key, status == 0)
        status == 0

      known ->
        known
    end
  end

  @doc """
  Queues `job` (a map with `:id` and `:change`), whose gate `fun` computes.
  A queued job of the same change is dropped for it; a running one finishes.
  """
  @spec submit(map(), (-> map())) :: :ok
  def submit(job, fun) do
    prior = Process.get(@worker)
    pid = worker()

    unless prior == pid and Map.has_key?(pending(), job.id) do
      send(pid, {:job, job, fun})
      Process.put(@pending, Map.put(pending(), job.id, job))
    end

    :ok
  end

  @doc "The submitted jobs with no verdict yet, by id."
  @spec pending() :: %{optional(term()) => map()}
  def pending, do: Process.get(@pending, %{})

  @doc """
  The verdicts and superseded jobs that arrived for this process, oldest
  first, without waiting: `{:verdict, job, check}` and `{:superseded, job}`.
  """
  @spec arrived() :: [{:verdict, map(), map()} | {:superseded, map()}]
  def arrived(acc \\ []) do
    receive do
      {:task_gate, job, check} -> arrived([{:verdict, job, check} | settle(acc, job)])
      {:task_gate_superseded, job} -> arrived([{:superseded, job} | settle(acc, job)])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp settle(acc, job) do
    Process.put(@pending, Map.delete(pending(), job.id))
    acc
  end

  @doc "Stops the worker and its running gate; pending jobs are forgotten."
  @spec stop() :: :ok
  def stop do
    case Process.delete(@worker) do
      pid when is_pid(pid) -> send(pid, :stop)
      _ -> :ok
    end

    Process.delete(@pending)
    :ok
  end

  defp worker do
    case Process.get(@worker) do
      pid when is_pid(pid) ->
        if Process.alive?(pid), do: pid, else: start()

      _ ->
        start()
    end
  end

  defp start do
    owner = self()

    pid =
      spawn(fn ->
        Process.monitor(owner)
        serve(%{owner: owner, running: nil, queue: []})
      end)

    Process.put(@worker, pid)
    pid
  end

  defp serve(s) do
    receive do
      {:job, job, fun} ->
        {dropped, queue} = Enum.split_with(s.queue, fn {j, _} -> j.change == job.change end)
        for {j, _} <- dropped, do: send(s.owner, {:task_gate_superseded, j})
        serve(next(%{s | queue: queue ++ [{job, fun}]}))

      {:DOWN, _ref, :process, pid, _reason} when pid == s.owner ->
        halt(s)

      {:DOWN, ref, :process, _pid, reason} ->
        case s.running do
          {_pid, ^ref, job} ->
            if reason != :normal, do: send(s.owner, {:task_gate, job, crashed(reason)})
            serve(next(%{s | running: nil}))

          _ ->
            serve(s)
        end

      :stop ->
        halt(s)
    end
  end

  defp next(%{running: nil, queue: [{job, fun} | rest]} = s) do
    owner = s.owner
    {pid, ref} = spawn_monitor(fn -> send(owner, {:task_gate, job, fun.()}) end)
    %{s | running: {pid, ref, job}, queue: rest}
  end

  defp next(s), do: s

  defp halt(%{running: {pid, _ref, job}}) do
    Process.exit(pid, :kill)

    with {exe, unit, _slice} <- job[:scope],
         ctl when is_binary(ctl) <- exe |> Path.dirname() |> Path.join("systemctl") do
      Lagrange.Loop.Spawn.cmd(ctl, ["--user", "stop", unit <> ".scope"],
        stderr_to_stdout: true,
        deadline: 60_000
      )
    end

    :ok
  end

  defp halt(_s), do: :ok

  defp crashed(reason) do
    %{
      passed: false,
      gaming: false,
      findings: [],
      failing: [],
      environment: :task_gate_crashed,
      tree: nil,
      log: nil,
      reason: inspect(reason, limit: 5)
    }
  end
end
