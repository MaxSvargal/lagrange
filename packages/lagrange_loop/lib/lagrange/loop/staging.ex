defmodule Lagrange.Loop.Staging do
  @moduledoc """
  The staging deploy (`coding-loop/FR-045`, `coding-loop/FR-046`). Each
  watch tick passes the base head here; with `loop: [staging: [host:]]`
  set and the head stable, it runs `mix host.deploy --host HOST --json`
  as the runner in a clean scratch worktree at the head, then each
  `smoke:` command, and on success moves `refs/deploy/staging` to the
  head.

  A failure leaves the ref unchanged. Exit 1 means the cutover failed and
  the previous release still serves, so nothing rolls back; exit 3 or a
  failed smoke means the new release serves, so `mix host.rollback` runs.
  Every failure sets the hold `staging`, which stops staging deploys and
  nothing else, and opens one item for the orchestrator with the failing
  step, its output's last lines and the rollback's result.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Inbox}
  alias Lagrange.Loop.Store.{Event, Hold}

  @ref "refs/deploy/staging"
  @hold "staging"
  @tail 20

  @type result ::
          :off
          | {:waiting, String.t()}
          | {:deployed, %{commit: String.t()}}
          | {:failed, %{commit: String.t(), step: String.t()}}

  @doc """
  Deploys `head` to the staging host of `config` when it is stable.
  Options: `:now`, `:cmd` (`fn argv, dir, env -> {output, status} end`,
  the commands the deploy runs), `:base` and `:worktrees`.
  """
  @spec tick(Path.t(), String.t(), keyword(), keyword()) :: result()
  def tick(root, head, config, opts \\ []) do
    staging = config[:staging] || []

    case staging[:host] do
      nil ->
        :off

      host ->
        case stable(root, head) do
          :ok -> deploy(root, head, host, staging, opts)
          {:wait, reason} -> {:waiting, reason}
        end
    end
  end

  defp stable(root, head) do
    cond do
      reason = held(root) -> {:wait, reason}
      Git.commit(root, @ref) == head -> {:wait, "staging already runs #{short(head)}"}
      true -> :ok
    end
  end

  @doc "Why staging deploys are held in `root`, or nil."
  @spec held(Path.t()) :: String.t() | nil
  def held(root) do
    Enum.find_value(active(root), fn hold ->
      "the hold #{@hold} set by #{hold.by}: #{hold.reason}; lift it with mix lagrange.loop resume --staging"
    end)
  end

  @doc "Sets the hold `staging` in `root` for `by`, the person or the orchestrator."
  @spec pause(Path.t(), String.t(), String.t()) :: :ok
  def pause(root, by, reason) do
    hold!(root, by, reason)
    event(root, "staging_paused", %{"by" => by, "reason" => reason})
    :ok
  end

  @doc "Lifts the hold `staging` in `root` for `by`; `{:ok, holds lifted}`."
  @spec resume(Path.t(), String.t()) :: {:ok, non_neg_integer()}
  def resume(root, by) do
    holds = active(root)
    Enum.each(holds, &Ash.update!(&1, %{lifted_by: by}, action: :lift))
    event(root, "staging_resumed", %{"by" => by, "lifted" => length(holds)})
    {:ok, length(holds)}
  end

  @doc "The staging deploys, failures, holds and lifts of `root`, one line each, oldest first."
  @spec log(Path.t()) :: String.t()
  def log(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(like(kind, "staging_%"))
    |> Ash.read!()
    |> Enum.map_join("", fn e ->
      data =
        e.data
        |> Map.drop(["output"])
        |> Enum.sort()
        |> Enum.map_join(" ", fn {k, v} ->
          "#{k}=#{if is_binary(v), do: v, else: JSON.encode!(v)}"
        end)

      "#{e.seq} #{e.kind} #{data}\n"
    end)
  end

  defp active(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == ^@hold and (is_nil(repo_root) or repo_root == ^root))
    |> Ash.read!()
  end

  defp deploy(root, head, host, staging, opts) do
    dir = scratch(root, head, opts)
    run = opts[:cmd] || (&cmd/3)
    env = Git.runner_env()

    with {:ok, _} <- step(run, "deps", ["mix", "deps.get"], dir, env),
         {:ok, _} <-
           step(run, "deploy", ["mix", "host.deploy", "--host", host, "--json"], dir, env),
         :ok <- smoke(run, staging[:smoke], dir, env) do
      Git.run!(root, ["update-ref", @ref, head])
      event(root, "staging_deployed", %{"commit" => head, "host" => host})
      {:deployed, %{commit: head}}
    else
      {:error, failure} ->
        rollback = if rollback?(failure), do: rollback(run, host, dir, env)
        failed(root, head, Map.put(failure, :rollback, rollback))
    end
  end

  defp step(run, name, argv, dir, env) do
    case run.(argv, dir, env) do
      {out, 0} ->
        {:ok, out}

      {out, status} ->
        {:error, %{step: name, command: Enum.join(argv, " "), status: status, output: out}}
    end
  end

  defp smoke(run, commands, dir, env) do
    Enum.reduce_while(commands, :ok, fn command, :ok ->
      case run.(["sh", "-c", command], dir, env) do
        {_out, 0} ->
          {:cont, :ok}

        {out, status} ->
          {:halt, {:error, %{step: "smoke", command: command, status: status, output: out}}}
      end
    end)
  end

  # Exit 3 of the deploy and a failed smoke leave the new release serving.
  defp rollback?(%{step: "smoke"}), do: true
  defp rollback?(%{step: "deploy", status: 3}), do: true
  defp rollback?(_failure), do: false

  defp rollback(run, host, dir, env) do
    {out, status} = run.(["mix", "host.rollback", "--host", host], dir, env)
    %{"status" => status, "output" => tail(out)}
  end

  defp failed(root, head, failure) do
    reason =
      "the staging deploy of #{short(head)} failed at #{failure.step}: `#{failure.command}` exited #{failure.status}"

    hold!(root, "runner", reason)

    data = %{
      "commit" => head,
      "step" => failure.step,
      "command" => failure.command,
      "status" => failure.status,
      "output" => tail(failure.output),
      "rollback" => failure.rollback
    }

    Inbox.open(root, %{
      kind: "staging",
      addressee: "orchestrator",
      reason: reason,
      evidence: "mix lagrange.loop log --staging",
      key: "staging:" <> head,
      data: data
    })

    event(root, "staging_failed", data)
    {:failed, %{commit: head, step: failure.step}}
  end

  defp hold!(root, by, reason),
    do:
      Ash.create!(
        Hold,
        %{repo_root: root, target: @hold, reason: reason, by: by, lifts: "resume --staging"},
        action: :place
      )

  defp tail(out),
    do: out |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")

  # A detached checkout of `head` beside the loop's worktrees, made once and
  # moved on each deploy; ignored build output survives, so a deploy does not
  # fetch and compile every dependency again.
  defp scratch(root, head, opts) do
    dir =
      Path.join(
        opts[:worktrees] || Path.join(Path.dirname(root), Path.basename(root) <> ".loop"),
        "staging"
      )

    if File.exists?(Path.join(dir, ".git")) do
      Git.run!(dir, ["checkout", "-q", "--detach", "--force", head])
      Git.run!(dir, ["clean", "-q", "-fdx", "-e", "/deps", "-e", "/_build"])
    else
      File.mkdir_p!(Path.dirname(dir))
      Git.run!(root, ["worktree", "add", "-q", "--detach", dir, head])
    end

    dir
  end

  defp cmd([exe | args], dir, env),
    do: System.cmd(exe, args, cd: dir, env: env, stderr_to_stdout: true)

  defp event(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

  defp short(sha), do: String.slice(sha, 0, 12)
end
