defmodule Gatehouse.Quiet.Precommit do
  @moduledoc "One detached local precommit per worktree, collected by job and tree (testing/FR-9181)."
  @moduledoc tier: :internal

  alias Gatehouse.{AtomicFile, Config, Events, Gates, Quiet, Verdicts}
  alias Gatehouse.HeavyRun.Queue.Tickets

  @job "GATEHOUSE_PRECOMMIT_JOB"

  def start(root, mix \\ System.find_executable("mix"), mode \\ :local) do
    dir = directory(root)
    tree = Gates.tree_hash(root) || Mix.raise("precommit: cannot snapshot the working tree")
    key = key(root, tree, mode)
    local = Path.join(dir, "worktree-" <> digest(root))
    active = Path.join(dir, "active-" <> key)

    Events.locked(local, fn ->
      case current(dir, local) do
        %{"key" => ^key, "id" => id} ->
          {id, Tickets.log_path(dir, id)}

        %{"id" => id} ->
          Mix.raise(
            "precommit: tree changed or different inputs, collect the active job with #{command(id)}"
          )

        nil ->
          id =
            Events.locked(active, fn ->
              case current(dir, active) do
                %{"id" => id} -> id
                nil -> launch(root, tree, dir, active, mix, mode, key)
              end
            end)

          AtomicFile.write!(local, id)
          {id, Tickets.log_path(dir, id)}
      end
    end)
  end

  defp current(dir, path) do
    with {:ok, id} <- File.read(path),
         %{} = job <- Tickets.read(dir, id),
         true <- running?(dir, job) do
      job
    else
      _ -> nil
    end
  end

  defp key(root, tree, mode) do
    base = Gatehouse.Base.ref(root)

    history =
      System.cmd("git", ["rev-parse", "--verify", "HEAD"], cd: root, stderr_to_stdout: true)

    target =
      System.cmd("git", ["rev-parse", "--verify", base <> "^{commit}"],
        cd: root,
        stderr_to_stdout: true
      )

    scope =
      if mode == :snapshot and elem(history, 1) == 0 and elem(target, 1) == 0,
        do: :shared,
        else: root

    digest(
      {scope, mode, tree, history, base, target, Verdicts.inputs(root, tree),
       Config.env("GATEHOUSE_ACTOR"), System.get_env("LAGRANGE_PATH"), Mix.env()}
    )
  end

  defp digest(value),
    do: :crypto.hash(:sha256, :erlang.term_to_binary(value)) |> Base.encode16(case: :lower)

  def command(id),
    do: "mix do deps.loadpaths --no-deps-check + gatehouse.quiet wait precommit #{id}"

  defp launch(root, tree, dir, active, mix, mode, key) do
    id = :crypto.strong_rand_bytes(12) |> Base.encode16(case: :lower)
    log = Tickets.log_path(dir, id)

    {cwd, env} =
      if mode == :snapshot, do: Gatehouse.CommitGate.snapshot(root, tree, id), else: {root, []}

    job = %{
      "root" => cwd,
      "id" => id,
      "tree" => tree,
      "key" => key,
      "snapshot" => mode == :snapshot
    }

    script = ~S"""
    umask 077
    nohup /bin/sh -c '
      "$1" precommit
      result=$?
      if [ -n "$4" ]; then
        cd "$3" && git worktree remove --force "$4" || echo "precommit: snapshot cleanup failed for $4"
      fi
      echo "$result" > "$2.tmp" && mv "$2.tmp" "$2"
    ' sh "$1" "$2" "$4" "$5" > "$3" 2>&1 </dev/null &
    echo $!
    """

    {pid, 0} =
      System.cmd(
        "/bin/sh",
        [
          "-c",
          script,
          "sh",
          mix,
          log <> ".exit",
          log,
          root,
          if(mode == :snapshot, do: cwd, else: "")
        ],
        cd: cwd,
        env: [{@job, JSON.encode!(job)} | env]
      )

    Tickets.write(dir, Map.put(job, "pid", String.trim(pid)))
    AtomicFile.write!(active, id)
    id
  end

  defp directory(root) do
    case Verdicts.path(root) do
      nil -> Mix.raise("precommit: a Git worktree is required")
      path -> Path.join(Path.dirname(path), "quiet")
    end
  end

  def tag(root, record) do
    with value when is_binary(value) <- Config.env(@job),
         {:ok, %{"root" => ^root, "tree" => tree, "id" => id}} <- JSON.decode(value) do
      if record.tree != tree do
        Mix.shell().error("precommit: tree changed during job #{id}, no pass recorded")
        exit({:shutdown, 75})
      end

      Map.put(record, :job, id)
    else
      _ -> record
    end
  end

  def wait(root, id, timeout, tail) do
    dir = directory(root)
    job = Regex.match?(~r/\A[a-f0-9]{24}\z/, id) && Tickets.read(dir, id)
    unless job, do: Mix.raise("unknown precommit job in this worktree")
    log = Tickets.log_path(dir, id)
    deadline = System.monotonic_time(:second) + timeout

    if await(dir, job, deadline) do
      with {:ok, text} <- File.read(log <> ".exit"),
           {status, ""} when status in 0..255 <- Integer.parse(String.trim(text)) do
        if status == 0 do
          verify(root, job)
        else
          {output, 0} = System.cmd("tail", ["-n", to_string(tail), log])
          {status, String.split(output, "\n", trim: true)}
        end
      else
        _ -> {75, ["precommit #{id}: missing or invalid result, see #{log}"]}
      end
    else
      {75, ["precommit #{id}: still running, see #{log}"]}
    end
  end

  defp running?(dir, job) do
    log = Tickets.log_path(dir, job["id"])
    not File.exists?(log <> ".exit") and (Quiet.alive?(job["pid"]) or Quiet.held?(log))
  end

  defp await(dir, job, deadline) do
    cond do
      not running?(dir, job) ->
        true

      System.monotonic_time(:second) >= deadline ->
        false

      true ->
        Process.sleep(500)
        await(dir, job, deadline)
    end
  end

  defp verify(root, %{"tree" => tree, "id" => id, "key" => key, "snapshot" => frozen}) do
    with ^tree <- Gates.tree_hash(root),
         ^key <- key(root, tree, if(frozen, do: :snapshot, else: :local)),
         %{"job" => ^id, "status" => "ok"} <- Verdicts.fetch(root, tree, "precommit") do
      {0, ["precommit #{id}: passed on tree #{String.slice(tree, 0, 12)}"]}
    else
      _ -> {75, ["precommit #{id}: tree changed or no matching pass, run a fresh precommit"]}
    end
  end
end
