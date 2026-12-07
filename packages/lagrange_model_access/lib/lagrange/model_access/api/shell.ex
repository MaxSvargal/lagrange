defmodule Lagrange.ModelAccess.Api.Shell do
  @moduledoc """
  Runs one `:api` tool command as a confined subprocess (`model-access/FR-050`):
  the same `ExSandbox` boundary, egress and cgroup the delegated CLI's child
  gets, through `Lagrange.ModelAccess.Cli.open_confined/3`.

  The port belongs to the calling process, so killing that process closes the
  port and the wrapper ends the command and its descendants.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Events
  alias Lagrange.ModelAccess.Cli.Env
  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.Storage.Backend, as: Files

  @output_cap 30_000
  @whole_limit 10_000_000
  @default_timeout_ms 120_000

  @type place :: %{
          required(:storage_path) => String.t(),
          required(:cwd) => String.t() | nil,
          optional(:egress) => term(),
          optional(:env) => [{String.t(), String.t()}]
        }

  @doc """
  Runs `argv` in `place`, with `stdin` as the command's input when given.
  Answers `{:ok, output}` on exit 0, `{:error, output}` otherwise; output is
  capped at #{@output_cap} characters.
  """
  @spec run([String.t()], place(), keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def run([command | args] = argv, place, opts \\ []) do
    if Files.remote?(place.storage_path),
      do: run_at_home(argv, place, opts),
      else: run_here(command, args, place, opts)
  end

  # ⚠️ At a remote home the gateway's own confinement applies; a command that
  # needs a narrowed egress cannot be given one there, so it is refused.
  defp run_at_home(argv, place, opts) do
    cwd = place.cwd || place.storage_path

    if Map.get(place, :egress) do
      {:error,
       "the command could not be started: egress limits are not enforced at a remote home"}
    else
      env =
        Env.invocation_env(Map.get(place, :env, []),
          home: Launch.agent_home(place.storage_path),
          toolchain: nil
        )

      env = for {name, value} <- env, value != nil, do: {name, value}

      case Files.start(cwd, argv, env: env, clean_env: true) do
        {:ok, runner} ->
          send(runner, {:write, Keyword.get(opts, :stdin, "")})
          send(runner, :close)
          deadline = Keyword.get(opts, :timeout_ms, @default_timeout_ms)

          try do
            collect(runner, "", deadline, Keyword.get(opts, :cap, @output_cap * 2))
          after
            Launch.terminate(runner)
          end

        {:error, reason} ->
          {:error, "the command could not be started: " <> inspect(reason)}
      end
    end
  end

  defp run_here(command, args, place, opts) do
    stdin = Keyword.get(opts, :stdin)

    port =
      Cli.open_confined(
        command,
        args,
        [
          storage_path: place.storage_path,
          workspace_path: place.cwd,
          egress: Map.get(place, :egress),
          env: Map.get(place, :env, [])
        ] ++ if(stdin, do: [prompt: stdin], else: [])
      )

    deadline = Keyword.get(opts, :timeout_ms, @default_timeout_ms)

    try do
      collect(port, "", deadline, Keyword.get(opts, :cap, @output_cap * 2))
    after
      Cli.close_confined(port)
    end
  rescue
    error in [ArgumentError, ErlangError, File.Error] ->
      {:error, "the command could not be started: " <> Exception.message(error)}
  end

  @doc """
  Runs `argv` for output a tool acts on rather than shows: all of it, or an
  error once it passes #{@whole_limit} bytes, never a silent part of it.
  """
  @spec whole([String.t()], place()) :: {:ok, String.t()} | {:error, String.t()}
  def whole(argv, place) do
    case run(argv, place, cap: @whole_limit + 1) do
      {:ok, output} when byte_size(output) > @whole_limit ->
        {:error, "the output is over #{@whole_limit} bytes"}

      result ->
        result
    end
  end

  defp collect(port, output, deadline, cap) do
    receive do
      {^port, {:data, data}} ->
        :ok = Events.acknowledge(port, byte_size(data))
        collect(port, capped(output <> data, cap), deadline, cap)

      {^port, {:exit_status, 0}} ->
        {:ok, output}

      {^port, {:exit_status, status}} ->
        {:error, output <> "\n(exit status #{status})"}
    after
      deadline -> {:error, output <> "\n(timed out after #{deadline} ms)"}
    end
  end

  defp capped(output, cap) when byte_size(output) > cap, do: binary_part(output, 0, cap)
  defp capped(output, _cap), do: output

  @doc "The text a tool result carries: valid UTF-8, at most the cap."
  @spec text(String.t()) :: String.t()
  def text(output) do
    output =
      if String.valid?(output), do: output, else: :unicode.characters_to_binary(output, :latin1)

    if String.length(output) > @output_cap,
      do: String.slice(output, 0, @output_cap) <> "\n(output truncated)",
      else: output
  end
end
