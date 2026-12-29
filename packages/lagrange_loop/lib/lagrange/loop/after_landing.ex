defmodule Lagrange.Loop.AfterLanding do
  @moduledoc """
  The host's steps after the base moves (`coding-loop/FR-684`): at a watch
  tick whose base head differs from the one recorded in `lagrange/after-landing`
  under the repository's common git directory, runs each command of the
  `loop:` section's `after_landing:` in order in the checkout, records one
  `after_landing` event per command (command, head, exit, seconds), then
  records the head. A command that fails, or runs past an hour, opens one
  inbox item keyed `after-landing: COMMAND` naming the head and its last
  lines; the item closes when the command passes again. Nothing a command
  does stops the other commands or the tick. The watch starts them with
  `start/4`, off the tick, one run per checkout at a time: under units in a
  unit of their own (`mix lagrange.loop after_landing`), which a restart of
  the watch leaves running.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Inbox}
  alias Lagrange.Loop.Store.Event

  @timeout_ms 3_600_000
  @tail_lines 20

  @doc """
  Runs the after-landing commands of `config` in `root` at base head
  `commit` unless they last ran there: `:ran` or `:current`.
  """
  @spec run(Path.t(), keyword(), String.t()) :: :ran | :current
  def run(root, config, commit) do
    if current?(root, config, commit) do
      :current
    else
      commands = config[:after_landing]
      keys = Enum.map(commands, &key/1)
      Enum.each(commands, &step(root, config, commit, &1, keys))
      marker = marker(root)
      File.mkdir_p!(Path.dirname(marker))
      File.write!(marker, commit)
      :ran
    end
  end

  defp current?(root, config, commit),
    do: (config[:after_landing] || []) == [] or File.read(marker(root)) == {:ok, commit}

  @doc """
  Starts `run/3` where the tick does not wait on it, unless `commit` is
  current: through `detach`, which starts its unit, else in a process of its
  own. `:started`, or `:running` while the last one is still going.
  """
  @spec start(Path.t(), keyword(), String.t(), (-> :started | :running) | nil) ::
          :started | :running | :current
  def start(root, config, commit, detach \\ nil) do
    name = {__MODULE__, root}

    cond do
      current?(root, config, commit) ->
        :current

      detach ->
        detach.()

      :global.whereis_name(name) != :undefined ->
        :running

      true ->
        {:ok, pid} =
          Task.start(fn ->
            receive do
              :go -> run(root, config, commit)
            end
          end)

        case :global.register_name(name, pid) do
          :yes ->
            send(pid, :go)
            :started

          :no ->
            Process.exit(pid, :kill)
            :running
        end
    end
  end

  defp step(root, config, commit, [exe | args] = argv, keys) do
    started = System.monotonic_time(:millisecond)
    {out, status} = cmd(root, exe, args)
    seconds = div(System.monotonic_time(:millisecond) - started, 1_000)
    shown = Enum.join(argv, " ")

    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "after_landing",
        data: %{"command" => shown, "head" => commit, "exit" => status, "seconds" => seconds}
      },
      action: :record
    )

    key = key(argv)

    if status == 0 do
      Inbox.close(root, key, keys -- [key])
    else
      reason =
        "after-landing command `#{shown}` exited #{status} at #{String.slice(commit, 0, 12)}:\n" <>
          tail(out)

      Inbox.alert(root, config, %{
        kind: "after_landing",
        addressee: "orchestrator",
        reason: reason,
        evidence: "the land log and the after_landing events of #{root}",
        key: key
      })

      Inbox.revise(root, key, reason)
    end
  end

  defp cmd(root, exe, args) do
    Lagrange.Loop.Spawn.cmd(exe, args, cd: root, stderr_to_stdout: true, deadline: @timeout_ms)
  rescue
    error -> {Exception.message(error), 127}
  end

  defp key(argv), do: "after-landing: " <> Enum.join(argv, " ")

  defp tail(out) do
    out |> String.split("\n", trim: true) |> Enum.take(-@tail_lines) |> Enum.join("\n")
  end

  defp marker(root) do
    common = Git.run!(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    Path.join([common, "lagrange", "after-landing"])
  end
end
