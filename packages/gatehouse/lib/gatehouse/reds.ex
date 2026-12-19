defmodule Gatehouse.Reds do
  @moduledoc """
  A gate's reds as they land: whether a red stops the run
  (`testing/FR-1832`), and each red said on stderr and appended to
  `.gatehouse/reds.jsonl` in the work tree, which a run empties at its start
  (`testing/FR-1833`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Config, Result}

  @env "GATEHOUSE_KEEP_GOING"
  @dir ".gatehouse"
  @ansi ~r/\e\[[0-9;]*m/

  @doc """
  Whether a run goes on past a red: unless `GATEHOUSE_KEEP_GOING=0`, which
  `mix gatehouse.run GATE --stop-at-first-red` sets for its run.
  """
  @spec keep_going?(String.t() | nil) :: boolean()
  def keep_going?(value \\ Config.env(@env)), do: value != "0"

  @doc "Makes this process's run, and the processes it starts, stop at their first red."
  @spec stop_at_first_red() :: :ok
  def stop_at_first_red,
    do: Config.put_scoped(:env, Map.put(Config.override(:env) || %{}, @env, "0"))

  @spec path(Path.t()) :: Path.t()
  def path(root), do: Path.join([root, @dir, "reds.jsonl"])

  @doc """
  Empties `root`'s record of reds, which a `.gatehouse/.gitignore` written
  where none is hides from git; a directory that cannot be written keeps the
  run going.
  """
  @spec reset(Path.t()) :: :ok
  def reset(root) do
    ignore = Path.join([root, @dir, ".gitignore"])

    with :ok <- File.mkdir_p(Path.dirname(ignore)),
         :ok <-
           if(File.exists?(ignore),
             do: :ok,
             else: File.write(ignore, "/reds.jsonl\n/.gitignore\n")
           ),
         do: File.write(path(root), "")

    :ok
  end

  @doc """
  Says the failed `result` on stderr and appends its rows to `root`'s record:
  the failed test's file and line, else one row per file the output names
  (`Gatehouse.Landing.findings/2`, `coding-loop/FR-10396`).
  """
  @spec record(Path.t(), Result.t()) :: :ok
  def record(root, %Result{step: step, message: message}) do
    failure = first_line(message)
    Mix.shell().error("gatehouse: red #{step.name}: #{failure}")
    at = DateTime.to_iso8601(DateTime.utc_now())

    rows =
      for {file, line} <- located(step.name, message) do
        [JSON.encode!(%{step: step.name, file: file, line: line, failure: failure, at: at}), "\n"]
      end

    File.write(path(root), rows, [:append])
    :ok
  end

  defp plain(message) when is_binary(message), do: String.replace(message, @ansi, "")
  defp plain(_message), do: ""

  defp first_line(message) do
    message
    |> plain()
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.find("failed", &(&1 != ""))
  end

  defp located(step, message) do
    case Regex.run(~r{(\S+_test\.exs):(\d+)}, plain(message)) do
      [_, file, line] -> [{file, String.to_integer(line)}]
      nil -> step |> Gatehouse.Landing.findings(plain(message)) |> Enum.map(&{&1.file, &1.line})
    end
  end
end
