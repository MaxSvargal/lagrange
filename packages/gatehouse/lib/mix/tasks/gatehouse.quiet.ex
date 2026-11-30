defmodule Mix.Tasks.Gatehouse.Quiet do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs compile, test or format printing only problems, or waits on a background job"
  @moduledoc """
  The quiet tools of a coder slot (`coding-loop/FR-1651`), `Gatehouse.Quiet`.
  Each run ends with one summary line, `quiet KIND: exit N, ...`, and exits
  with the run's status.

      mix gatehouse.quiet compile [ARGS]   # errors and warnings, each with FILE:LINE
      mix gatehouse.quiet test [ARGS]      # failing tests with FILE:LINE, problems, totals
      mix gatehouse.quiet format [ARGS]    # only the files mix format changed
      mix gatehouse.quiet wait FILE [--pid PID] [--tail 40] [--timeout 3000]

  `wait` blocks until no process of this user holds FILE open (and PID, when
  given, has ended), then prints its last lines and the exit its own summary
  line holds, so a job the harness moved to the background is read once.
  A run that names no problem and fails prints its last 20 lines.
  """
  use Mix.Task

  alias Gatehouse.Quiet

  @usage "usage: mix gatehouse.quiet compile|test|format [ARGS] or mix gatehouse.quiet wait FILE [--pid PID] [--tail N] [--timeout SECONDS]"
  @formatted ~w(.ex .exs .heex .eex)
  @fallback 20

  @impl Mix.Task
  def run(["compile" | args]) do
    {output, status} = mix(["compile" | args])
    problems = Quiet.problems(output)
    shown = shown(problems, output, status)

    finish("compile", status, shown, [
      {"errors", Enum.count(problems, &(&1 =~ ~r/(^|: )error: /))},
      {"warnings", Enum.count(problems, &(&1 =~ ~r/(^|: )warning: /))}
    ])
  end

  def run(["test" | args]) do
    {output, status} = mix(["test", "--no-color" | args])
    lines = Quiet.failures(output)
    failed = Enum.count(lines, &(&1 =~ ~r/^\d+\) test /))
    finish("test", status, shown(lines, output, status), [{"failing tests", failed}])
  end

  def run(["format" | args]) do
    root = Gatehouse.Config.override(:root) || File.cwd!()
    since = System.os_time(:second) - 1
    paths = formatted_paths(root)
    before = Quiet.stamps(root, paths, since)
    {output, status} = mix(["format" | args])
    changed = Quiet.changed(root, before, Quiet.stamps(root, paths, since))
    shown = if status == 0, do: changed, else: changed ++ Quiet.tail(output, @fallback)
    finish("format", status, shown, [{"files changed", length(changed)}])
  end

  def run(["wait" | argv]) do
    {opts, args} =
      OptionParser.parse!(argv, strict: [pid: :string, tail: :integer, timeout: :integer])

    file =
      case args do
        [file] -> Path.expand(file)
        _ -> Mix.raise(@usage)
      end

    deadline = System.monotonic_time(:second) + Keyword.get(opts, :timeout, 3000)
    ended? = await(file, opts[:pid], deadline)
    output = if File.exists?(file), do: File.read!(file), else: ""

    for line <- Quiet.tail(output, Keyword.get(opts, :tail, 40)),
        do: Mix.shell().info(line)

    status = Quiet.exit_of(output)

    if ended? do
      Mix.shell().info(Quiet.summary("wait", status, []))
      if is_integer(status) and status != 0, do: exit({:shutdown, status})
    else
      Mix.shell().info(Quiet.summary("wait", :unknown, [{"still running", 1}]))
      exit({:shutdown, 1})
    end
  end

  def run(_argv), do: Mix.raise(@usage)

  defp await(file, pid, deadline) do
    cond do
      not (Quiet.held?(file) or (pid != nil and Quiet.alive?(pid))) ->
        true

      System.monotonic_time(:second) >= deadline ->
        false

      true ->
        Process.sleep(250)
        await(file, pid, deadline)
    end
  end

  defp mix(args) do
    case Gatehouse.Config.override(:quiet_mix) do
      run when is_function(run, 1) ->
        run.(args)

      nil ->
        System.cmd(System.find_executable("mix") || "mix", args, stderr_to_stdout: true)
    end
  end

  defp shown([], output, status) when status != 0, do: Quiet.tail(output, @fallback)
  defp shown(lines, _output, _status), do: lines

  defp finish(kind, status, lines, counts) do
    for line <- lines, do: Mix.shell().info(line)
    Mix.shell().info(Quiet.summary(kind, status, counts))
    if status != 0, do: exit({:shutdown, status})
  end

  defp formatted_paths(root) do
    case System.cmd("git", ["-C", root, "ls-files", "-co", "--exclude-standard"],
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        out |> String.split("\n", trim: true) |> Enum.filter(&(Path.extname(&1) in @formatted))

      _ ->
        []
    end
  end
end
