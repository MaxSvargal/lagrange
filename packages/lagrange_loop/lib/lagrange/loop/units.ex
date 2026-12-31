defmodule Lagrange.Loop.Units do
  @moduledoc """
  The transient user units of the loop's runs and answers
  (`coding-loop/FR-662`): the outcome codes other than 0 that end a run by
  design are a success to the service manager, and the watch records each
  failed unit whose process is gone as a `unit_ended` event, then resets it.
  A failed `lagrange-*` unit the loop does not name, one started by hand
  among them, also becomes an inbox item with its reason
  (`coding-loop/FR-12477`).
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Loop.{Inbox, Runner}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @prefixes ~w(lagrange-loop- lagrange-answer- lagrange-prepush-)
  @by_design [:converged, :waiting, :stalled, :refused]
  @outcomes @by_design ++ [:failed]

  defp by_design, do: Enum.map(@by_design, &Runner.exit_code/1)

  @doc "The unit property that takes the outcome codes other than 0 as a success."
  @spec success_property() :: String.t()
  def success_property,
    do: "SuccessExitStatus=" <> Enum.map_join(by_design() -- [0], " ", &to_string/1)

  @doc """
  Whether the exit `code` of a unit, as a number or the text `systemctl`
  shows, is a failure: neither 0 nor an outcome code that ends a run by
  design. A unit with no recorded exit is one.
  """
  @spec failure?(integer() | String.t() | nil) :: boolean()
  def failure?(code) when is_binary(code), do: code |> number() |> failure?()
  def failure?(code), do: code not in by_design()

  @doc """
  Records each failed `lagrange-*` unit whose main process is gone in `root`
  and resets it, with the `systemctl` on `path`. A unit with
  a live process and a unit installed on disk (a watch's own service) are
  left alone. With no `systemctl` nothing runs, and that is said once.
  """
  @spec collect(Path.t(), String.t()) :: :ok | {:error, String.t()}
  def collect(root, path) do
    list = ~w(--user list-units --all --state=failed --plain --no-legend lagrange-*)

    with {:ok, systemctl} <- systemctl(path),
         {:ok, out} <- cmd(systemctl, list) do
      for unit <- failed(out),
          {:ok, %{"MainPID" => "0"} = props} <- [show(systemctl, unit)],
          props["Transient"] != "no" do
        record(root, unit, props)
        cmd(systemctl, ["--user", "reset-failed", unit])
      end

      :ok
    else
      {:error, reason} = error ->
        once(reason)
        error
    end
  end

  defp failed(out) do
    for line <- String.split(out, "\n"),
        [unit | _] <- [String.split(line)],
        do: unit
  end

  defp show(systemctl, unit) do
    names = ~w(MainPID ExecMainStatus Transient Result InactiveEnterTimestamp)
    props = Enum.flat_map(names, &["-p", &1])

    with {:ok, out} <- cmd(systemctl, ["--user", "show"] ++ props ++ [unit]) do
      {:ok,
       for(
         line <- String.split(out, "\n"),
         [k, v] <- [String.split(line, "=", parts: 2)],
         into: %{},
         do: {k, String.trim(v)}
       )}
    end
  end

  defp record(root, unit, props) do
    name = String.replace_suffix(unit, ".service", "")
    prefix = Enum.find(@prefixes, &String.starts_with?(name, &1))
    run = String.replace_prefix(name, prefix || "lagrange-", "")
    code = number(props["ExecMainStatus"] || "")
    # An outcome code means something only from a unit the loop started.
    outcome =
      prefix &&
        Enum.find_value(@outcomes, &if(Runner.exit_code(&1) == code, do: to_string(&1)))

    Ash.create!(
      Event,
      Map.merge(owner(root, prefix, run), %{
        repo_root: root,
        kind: "unit_ended",
        data: %{"unit" => name, "code" => code, "outcome" => outcome || "crash", "run" => run}
      }),
      action: :record
    )

    if is_nil(prefix), do: raise_item(root, name, code, props)
  end

  defp raise_item(root, name, code, props) do
    Inbox.open(root, %{
      kind: "alert",
      addressee: "orchestrator",
      key: "unit_failed:" <> name,
      reason:
        "unit #{name} failed: result #{props["Result"] || "unknown"}, " <>
          "exit status #{code || "unknown"}, at #{props["InactiveEnterTimestamp"] || "unknown"}. " <>
          "It was reset; start it again if its work is still wanted.",
      data: %{"unit" => name, "code" => code}
    })
  end

  # The loop or task run of `root` that the unit's name points to, if any.
  defp owner(root, "lagrange-loop-", run) do
    case read(Loop, root, run) do
      [loop] -> %{loop_id: loop.id, change: hd(loop.changes)}
      _ -> %{}
    end
  end

  defp owner(root, "lagrange-answer-", run) do
    case read(TaskRun, root, run) do
      [r] -> %{loop_id: r.loop_id, task_run_id: r.id, change: r.change, task: r.task}
      _ -> %{}
    end
  end

  defp owner(_root, _prefix, _run), do: %{}

  defp read(resource, root, run) do
    if run =~ ~r/^[0-9a-f-]+$/,
      do:
        resource
        |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: run})
        |> Ash.read!(),
      else: []
  end

  defp systemctl(path) do
    case :os.find_executable(~c"systemctl", String.to_charlist(path)) do
      false -> {:error, "no systemctl on PATH; ended loop units are not collected"}
      found -> {:ok, List.to_string(found)}
    end
  end

  defp cmd(exe, args) do
    case Lagrange.Loop.Spawn.cmd(exe, args, stderr_to_stdout: true, deadline: 60_000) do
      {out, 0} -> {:ok, out}
      {out, code} -> {:error, "systemctl exited #{code}: #{String.trim(out)}"}
    end
  end

  defp number(text) do
    case Integer.parse(text) do
      {n, ""} -> n
      _ -> nil
    end
  end

  defp once(reason) do
    if :persistent_term.get({__MODULE__, :said}, nil) != reason do
      :persistent_term.put({__MODULE__, :said}, reason)
      Logger.warning("watch: " <> reason)
    end
  end
end
