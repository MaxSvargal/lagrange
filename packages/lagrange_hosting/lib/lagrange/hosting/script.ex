defmodule Lagrange.Hosting.Script do
  @moduledoc """
  Runs one shell command in an application's sandbox, the one way the
  platform does (`agents/FR-316`): in `/workspace` with its credential when
  present, stdin closed, its output tailed and its JSON lines decoded. A sandbox
  runs one mix command at a time per build directory (`sandbox/FR-312`).
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Credentials

  @timeout 120_000
  @tail_limit 16 * 1024

  @type result :: %{
          status: non_neg_integer(),
          stdout: String.t(),
          stderr: String.t(),
          tail: String.t(),
          lines: [map()]
        }

  @doc """
  Runs `command`. Options:

    * `:timeout` -- milliseconds, 120 s by default.
    * `:dir` -- where it runs, `/workspace` by default.
    * `:env` -- `:optional` (the default) sources the credential when it is
      there, `:required` always.
    * `:files` -- `[{path, contents}]` written before the command runs.
    * `:prefix` -- only stdout lines carrying it are read for JSON, after it.
  """
  @spec run(struct(), String.t(), keyword()) :: {:ok, result()} | {:error, term()}
  def run(record, command, opts \\ []) do
    :ok = Credentials.ensure(record)

    script =
      files(Keyword.get(opts, :files, [])) <> "exec < /dev/null\n" <> environment(command, opts)

    executed =
      in_turn(record, command, fn ->
        Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", script]},
          timeout: Keyword.get(opts, :timeout, @timeout)
        )
      end)

    case executed do
      {:ok, %{exit_status: status} = done} ->
        stdout = done[:stdout] || ""
        stderr = done[:stderr] || ""

        {:ok,
         %{
           status: status,
           stdout: stdout,
           stderr: stderr,
           tail: tail(stderr <> stdout),
           lines: lines(stdout, Keyword.get(opts, :prefix))
         }}

      {:error, reason} ->
        {:error, reason}
    end
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  @doc false
  @spec in_turn(struct(), String.t(), (-> result)) :: result when result: term()
  def in_turn(%{id: id}, command, fun) when is_function(fun, 0) do
    if mix?(command),
      do: :global.trans({{__MODULE__, id, mix_env(command)}, self()}, fun, [node()], :infinity),
      else: fun.()
  end

  defp mix?(command), do: Regex.match?(~r/(^|[\s;&|({])mix\s/, command)

  defp mix_env(command) do
    case Regex.run(~r/(?:^|[\s;&|({])MIX_ENV=(\w+)/, command) do
      [_match, env] when env != "dev" -> env
      _dev -> nil
    end
  end

  @doc "Decodes the JSON objects among `output`'s lines, after `prefix` when given."
  @spec lines(String.t(), String.t() | nil) :: [map()]
  def lines(output, prefix \\ nil) do
    output
    |> String.split("\n", trim: true)
    |> Enum.flat_map(fn line ->
      with {:ok, json} <- after_prefix(line, prefix),
           {:ok, %{} = object} <- Jason.decode(json) do
        [object]
      else
        _not_an_object -> []
      end
    end)
  end

  defp after_prefix(line, nil), do: {:ok, line}

  defp after_prefix(line, prefix) do
    case String.split(line, prefix, parts: 2) do
      [_before, json] -> {:ok, json}
      [_none] -> :none
    end
  end

  defp files(files) do
    Enum.map_join(files, "", fn {path, contents} ->
      marker = "LAGRANGE_#{System.unique_integer([:positive])}"

      "mkdir -p #{Path.dirname(path)} && cat > #{path} <<'#{marker}'\n" <>
        contents <> "\n#{marker}\n"
    end)
  end

  defp environment(command, opts) do
    dir = Keyword.get(opts, :dir, "/workspace")

    case Keyword.get(opts, :env, :optional) do
      :optional -> Credentials.with_optional_env(command, dir)
      :required -> Credentials.with_env(command, dir)
    end
  end

  @doc """
  The last `limit` bytes of `output`, starting on a whole character: what a
  command printed, bounded before a model reads it (`agents/FR-310`).
  """
  @spec tail(String.t(), pos_integer()) :: String.t()
  def tail(output, limit \\ @tail_limit)
  def tail(output, limit) when byte_size(output) <= limit, do: output

  def tail(output, limit),
    do: output |> binary_part(byte_size(output) - limit, limit) |> whole()

  defp whole(<<byte, rest::binary>>) when byte in 0x80..0xBF, do: whole(rest)
  defp whole(text), do: text
end
