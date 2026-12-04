defmodule Lagrange.Loop.DepsDrift do
  @moduledoc """
  The nightly dependency bump (`coding-loop/FR-804`). For each candidate of
  `Gatehouse.DepsDrift` (`testing/FR-1385`) whose branch
  `lane/deps-PACKAGE-VERSION` the server does not hold, it opens that lane
  from the base tip, applies the bump, commits it, runs `mix precommit` and
  `mix prepush` in the lane and pushes the branch to the server, green or
  red. The bump of an advisory or a retired package is its lock's writer
  (`testing/FR-938`); of a breaking release, the requirement in the
  project's `mix.exs` raised to `~> MAJOR.MINOR` of the release, then
  `mix deps.update PACKAGE`.

  A green lane records one `deps_bump` event with `passed`. A lane whose
  bump, commit or gate fails records it with `failed` and opens one inbox
  item of kind `dependency` keyed `deps:PACKAGE:VERSION`, naming the
  failing step and its log; the key keeps a later night from opening a
  second one. A candidate whose branch the server holds is skipped: no
  lane, no event, no item. Each step's output goes to
  `deps-drift/NAME-STEP.log` in the repository's git directory. The lane's
  worktree and local branch are removed once its outcome is recorded: the
  server's branch carries the attempt.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Inbox}
  alias Lagrange.Loop.Store.Event

  @unset ~w(CLAUDE_PROJECT_DIR MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)

  @typedoc "What happened to a candidate's lane, by its name."
  @type outcome :: {String.t(), :held | :passed | {:failed, String.t(), Path.t()}}

  @doc """
  Bumps every candidate under `root` the server holds no lane for.

  Options: `:remote` (the server, default `server`; the loop host's seat
  clone passes `origin`, its mirror), and, each for a test, `:candidates`
  (a function of the root, default `Gatehouse.DepsDrift.candidates/1`),
  `:lane` (a function of the root, the lane name and the base returning
  `{:ok, dir}` or `{:error, reason}`, default
  `Gatehouse.OpenSpec.LaneNew.create/3`), `:run` (a function of a shell
  command, its directory and its log path returning its exit status) and
  `:base` (default the server's tip of `Gatehouse.Base.ref/1`).
  """
  @spec run(Path.t(), keyword()) :: {:ok, [outcome()]} | {:error, [String.t()]}
  def run(root, opts \\ []) do
    candidates = Keyword.get(opts, :candidates, &Gatehouse.DepsDrift.candidates/1)
    remote = Keyword.get(opts, :remote, "server")
    branch = Gatehouse.Base.ref(root)

    with {:ok, found} <- candidates.(root),
         {:ok, held} <- held(root, remote),
         :ok <- fetch(root, remote, branch) do
      opts = Keyword.merge(opts, remote: remote, base: opts[:base] || "#{remote}/#{branch}")
      logs = logs(root)

      outcomes =
        for {name, candidate} <-
              found |> Enum.map(&{lane_name(&1), &1}) |> Enum.uniq_by(&elem(&1, 0)) do
          if ("lane/" <> name) in held,
            do: {name, :held},
            else: {name, bump(root, name, candidate, logs, opts)}
        end

      {:ok, outcomes}
    end
  end

  # The lane name of a candidate: `deps-PACKAGE-VERSION`.
  defp lane_name(candidate),
    do:
      "deps-#{candidate.package}-#{version(candidate)}"
      |> String.replace(~r/[^A-Za-z0-9._-]/, "-")

  defp version(candidate), do: candidate.target || candidate.version

  defp held(root, remote) do
    case Git.run(root, ["ls-remote", "--heads", remote, "refs/heads/lane/deps-*"]) do
      {:ok, out} ->
        {:ok,
         for(
           line <- String.split(out, "\n", trim: true),
           [_, "refs/heads/" <> b] <- [String.split(line, "\t")],
           do: b
         )}

      {:error, {_status, out}} ->
        {:error, ["cannot list the lanes of #{remote}: #{String.trim(out)}"]}
    end
  end

  defp fetch(root, remote, branch) do
    case Git.run(root, ["fetch", "-q", remote, branch]) do
      {:ok, _} ->
        :ok

      {:error, {_status, out}} ->
        {:error, ["cannot fetch #{remote} #{branch}: #{String.trim(out)}"]}
    end
  end

  defp logs(root) do
    git_dir = Git.run!(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    dir = Path.join(String.trim(git_dir), "deps-drift")
    File.mkdir_p!(dir)
    dir
  end

  defp bump(root, name, candidate, logs, opts) do
    lane = Keyword.get(opts, :lane, &open_lane/3)
    run = Keyword.get(opts, :run, &shell/3)
    remote = opts[:remote]
    log = fn step -> Path.join(logs, "#{name}-#{step}.log") end

    result =
      case step("lane", log, fn -> lane.(root, name, opts[:base]) end) do
        {:ok, dir} ->
          result = in_lane(dir, name, candidate, remote, run, log)
          drop_lane(root, dir, name)
          result

        failed ->
          failed
      end

    outcome =
      case result do
        :ok -> :passed
        {:failed, step, path} -> {:failed, step, path}
      end

    record(root, name, candidate, remote, outcome)
    outcome
  end

  # The bump, its commit and the gates; a committed lane is pushed, green or red.
  defp in_lane(dir, name, candidate, remote, run, log) do
    with :ok <- step("bump", log, fn -> apply_bump(dir, candidate, run, log.("bump")) end),
         :ok <- step("commit", log, fn -> commit(dir, candidate, run, log.("commit")) end) do
      gates =
        with :ok <-
               step("precommit", log, fn ->
                 status(run.("mix precommit", dir, log.("precommit")))
               end) do
          step("prepush", log, fn -> status(run.("mix prepush", dir, log.("prepush"))) end)
        end

      pushed = step("push", log, fn -> push(dir, name, remote, run, log.("push")) end)
      if gates == :ok, do: pushed, else: gates
    end
  end

  # A step's result: `:ok` (or `{:ok, value}`) passes; anything else fails
  # naming the step and its log.
  defp step(step, log, fun) do
    case fun.() do
      :ok -> :ok
      {:ok, value} -> {:ok, value}
      {:error, reason} -> failed(step, log.(step), reason)
      :failed -> {:failed, step, log.(step)}
    end
  end

  defp failed(step, path, reason) do
    File.write!(path, to_string(reason) <> "\n", [:append])
    {:failed, step, path}
  end

  defp status(0), do: :ok
  defp status(_), do: :failed

  defp open_lane(root, name, base) do
    Gatehouse.OpenSpec.LaneNew.create(root, name, base: base)
  end

  defp drop_lane(root, dir, name) do
    Git.run(root, ["worktree", "remove", "--force", dir])
    Git.run(root, ["branch", "-q", "-D", "lane/" <> name])
    :ok
  end

  defp apply_bump(dir, %{kind: :breaking} = c, run, log) do
    mix_exs = Path.join([dir, c.project, "mix.exs"])
    text = File.read!(mix_exs)
    pattern = ~r/(\{\s*:#{Regex.escape(c.package)}\s*,\s*")#{Regex.escape(c.requirement)}(")/

    if Regex.match?(pattern, text) do
      File.write!(mix_exs, Regex.replace(pattern, text, "\\1#{requirement(c.target)}\\2"))
      status(run.("mix deps.update #{c.package}", Path.join(dir, c.project), log))
    else
      {:error,
       "#{Path.join(c.project, "mix.exs")} holds no requirement #{c.requirement} for #{c.package}"}
    end
  end

  defp apply_bump(dir, %{writer: %{cd: cd, command: command}}, run, log),
    do: status(run.(command, Path.join(dir, cd), log))

  defp requirement(release) do
    case Version.parse(release) do
      {:ok, v} -> "~> #{v.major}.#{v.minor}"
      :error -> "~> #{release}"
    end
  end

  defp commit(dir, candidate, run, log) do
    message =
      "Bump #{candidate.package} to #{version(candidate)}\n\n" <>
        "Kind: #{candidate.kind}\n" <>
        if(candidate.advisory, do: "Advisory: #{candidate.advisory}\n", else: "") <>
        "Lock: #{candidate.lockfile}\n"

    message_file = log <> ".message"
    File.write!(message_file, message)

    with :ok <- status(run.("git add -A", dir, log)) do
      status(run.("git commit -q -F #{shell_quote(message_file)}", dir, log))
    end
  end

  defp push(dir, name, remote, run, log),
    do: status(run.("git push -q #{shell_quote(remote)} HEAD:refs/heads/lane/#{name}", dir, log))

  defp record(root, name, candidate, remote, outcome) do
    {result, data} =
      case outcome do
        :passed -> {"passed", %{}}
        {:failed, step, path} -> {"failed", %{"step" => step, "log" => path}}
      end

    data =
      Map.merge(data, %{
        "lane" => "lane/" <> name,
        "package" => candidate.package,
        "version" => version(candidate),
        "candidate" => to_string(candidate.kind),
        "outcome" => result
      })

    Ash.create!(Event, %{repo_root: root, kind: "deps_bump", data: data}, action: :record)

    with {:failed, step, path} <- outcome do
      Inbox.open(root, %{
        kind: "dependency",
        addressee: "person",
        key: "deps:#{candidate.package}:#{version(candidate)}",
        reason:
          "the #{candidate.kind} bump of #{candidate.package} to #{version(candidate)} failed at #{step}; " <>
            "lane/#{name} on #{remote} carries the attempt when it was committed",
        evidence: path,
        data: data
      })
    end

    :ok
  end

  defp shell(command, dir, log) do
    {_, status} =
      System.cmd("sh", ["-c", command],
        cd: dir,
        stderr_to_stdout: true,
        into: File.stream!(log, [:append]),
        env: Enum.map(@unset, &{&1, nil})
      )

    status
  end

  defp shell_quote(text), do: "'" <> String.replace(text, "'", "'\\''") <> "'"
end
