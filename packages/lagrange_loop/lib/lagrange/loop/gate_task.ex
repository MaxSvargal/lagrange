defmodule Lagrange.Loop.GateTask do
  @moduledoc """
  The commands of a `gate` task the runner runs with no model turn
  (`coding-loop/FR-2158`): the backticked commands of its `Verify:` line, or
  else of its text, each a `mix` task the checkout defines or `openspec
  validate`, with plain arguments, run without a shell.
  """
  @moduledoc tier: :internal

  @verify ~r/\bVerify:(.*?)(?=Fault-injection|Caught-by|\z)/s
  @unsafe ["&&", "||", ";", "|", ">", "<", "$(", "`", "&", "\n"]

  @doc """
  `{:run, argvs}` when every command of `text` is allowed under `defined` (the
  checkout's Mix tasks), else `{:refused, commands}` naming the commands it
  will not run, or the whole text when it names none.
  """
  @spec plan(String.t(), MapSet.t(String.t()) | :unknown) ::
          {:run, [[String.t()]]} | {:refused, [String.t()]}
  def plan(text, defined) do
    case commands(text) do
      [] ->
        {:refused, [String.trim(text)]}

      commands ->
        case Enum.reject(commands, &allowed?(&1, defined)) do
          [] -> {:run, Enum.map(commands, &OptionParser.split/1)}
          refused -> {:refused, refused}
        end
    end
  end

  @doc "The backticked commands of `text`'s `Verify:` line, or else of all of `text`."
  @spec commands(String.t()) :: [String.t()]
  def commands(text) do
    from =
      case Regex.run(@verify, text) do
        [_, part] -> part
        nil -> text
      end

    for [_, span] <- Regex.scan(~r/`([^`]+)`/, from), do: String.trim(span)
  end

  defp allowed?(command, defined) do
    not Enum.any?(@unsafe, &String.contains?(command, &1)) and
      case OptionParser.split(command) do
        ["openspec", "validate" | _] -> true
        ["mix", name | _] -> mix_task?(name, defined)
        _ -> false
      end
  end

  defp mix_task?(name, :unknown), do: builtin?(name)
  defp mix_task?(name, defined), do: MapSet.member?(defined, name) or builtin?(name)

  defp builtin?(name) do
    Code.ensure_loaded?(Mix.Task) and
      case Mix.Task.get(name) do
        nil -> false
        module -> Application.get_application(module) == :mix
      end
  end

  @doc """
  Runs each argv in `dir` through `run` (`fn argv, dir -> {output, status}`), in
  order, stopping at the first that exits non-zero: `{:green, results}` or
  `{:red, command, output, status, results}`, `results` the `{command, output}`
  of each green one.
  """
  @spec run([[String.t()]], Path.t(), (list(), Path.t() -> {String.t(), integer()})) ::
          {:green, [{String.t(), String.t()}]}
          | {:red, String.t(), String.t(), integer(), [{String.t(), String.t()}]}
  def run(argvs, dir, run) do
    Enum.reduce_while(argvs, {:green, []}, fn argv, {:green, done} ->
      command = Enum.join(argv, " ")

      case run.(argv, dir) do
        {out, 0} -> {:cont, {:green, done ++ [{command, out}]}}
        {out, status} -> {:halt, {:red, command, out, status, done}}
      end
    end)
  end

  @doc "Runs `argv` in `dir` with no shell, as an agent's gate run."
  @spec here([String.t()], Path.t()) :: {String.t(), integer()}
  def here([exe | args], dir) do
    case System.find_executable(exe) do
      nil ->
        {"#{exe}: not found", 127}

      path ->
        Lagrange.Loop.Spawn.cmd(path, args,
          deadline: 3_600_000,
          cd: dir,
          stderr_to_stdout: true,
          env: [{"GATEHOUSE_ACTOR", "agent"}, {"GATEHOUSE_LOOP", "1"}, {"CLAUDECODE", nil}]
        )
    end
  end

  @doc "The last `n` lines of `output`."
  @spec tail(String.t(), pos_integer()) :: String.t()
  def tail(output, n \\ 5),
    do: output |> String.trim_trailing() |> String.split("\n") |> Enum.take(-n) |> Enum.join("\n")
end
