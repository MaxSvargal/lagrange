defmodule Axonn.ModelAccess.Api.Shell do
  @moduledoc """
  Runs one `:api` tool command as a confined subprocess (`model-access/FR-050`):
  the same `ExSandbox` boundary, egress and cgroup the delegated CLI's child
  gets, through `Axonn.ModelAccess.Cli.Launch.port_options/3`.

  The port belongs to the calling process, so killing that process closes the
  port and the wrapper ends the command and its descendants.
  """

  alias Axonn.ModelAccess.Cli.Events
  alias Axonn.ModelAccess.Cli.Launch

  @output_cap 30_000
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
  def run([command | args], place, opts \\ []) do
    stdin = Keyword.get(opts, :stdin)

    port_opts =
      Launch.port_options(
        command,
        args,
        [
          storage_path: place.storage_path,
          workspace_path: place.cwd,
          egress: Map.get(place, :egress),
          env: Map.get(place, :env, [])
        ] ++ if(stdin, do: [prompt: stdin], else: [])
      )

    port = Port.open({:spawn_executable, Launch.wrapper_path()}, port_opts)
    deadline = Keyword.get(opts, :timeout_ms, @default_timeout_ms)

    try do
      collect(port, "", deadline)
    after
      Launch.terminate(port)
    end
  rescue
    error in [ArgumentError, ErlangError, File.Error] ->
      {:error, "the command could not be started: " <> Exception.message(error)}
  end

  defp collect(port, output, deadline) do
    receive do
      {^port, {:data, data}} ->
        :ok = Events.acknowledge(port, byte_size(data))
        collect(port, capped(output <> data), deadline)

      {^port, {:exit_status, 0}} ->
        {:ok, output}

      {^port, {:exit_status, status}} ->
        {:error, output <> "\n(exit status #{status})"}
    after
      deadline -> {:error, output <> "\n(timed out after #{deadline} ms)"}
    end
  end

  defp capped(output) when byte_size(output) > @output_cap * 2,
    do: binary_part(output, 0, @output_cap * 2)

  defp capped(output), do: output

  @doc "The text a tool result carries: valid UTF-8, at most the cap."
  @spec text(String.t()) :: String.t()
  def text(output) do
    output = if String.valid?(output), do: output, else: :unicode.characters_to_binary(output, :latin1)

    if String.length(output) > @output_cap,
      do: String.slice(output, 0, @output_cap) <> "\n(output truncated)",
      else: output
  end
end
