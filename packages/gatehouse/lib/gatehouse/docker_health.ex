defmodule Gatehouse.DockerHealth do
  @moduledoc """
  Checks the Docker VM before the first `:integration_docker` lane starts
  (`testing/FR-1076`): `docker info` answers 0 within 10 s and a named
  volume can be created and removed within 10 s, which writes the VM's disk.
  A failed check drops the Docker lanes, prints the `environment:` line and
  holds it, so the test step ends with it once its other lanes ran and
  `Gatehouse.Environment` confirms it as kind `docker`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @timeout_ms 10_000
  @prefix "gatehouse-probe-"
  @held {__MODULE__, :held}
  @fix "restart Docker Desktop; if the disk stays read-only, reset its disk image"

  @doc """
  `lanes`, each `{tag, lane}`, less the `:integration_docker` ones when the
  check fails; the check runs only when one is among them and a `docker`
  executable exists.
  """
  @spec keep([{atom(), term()}]) :: [{atom(), term()}]
  def keep(lanes) do
    with true <- Enum.any?(lanes, &(elem(&1, 0) == :integration_docker)),
         {:environment, :docker, line} <- check() do
      Mix.shell().error(line)
      Process.put(@held, line)
      Enum.reject(lanes, &(elem(&1, 0) == :integration_docker))
    else
      _ -> lanes
    end
  end

  @doc "Takes the held `environment:` line of a failed check, or `nil`."
  @spec release() :: String.t() | nil
  def release, do: Process.delete(@held)

  @doc "Raises the held line, so the step ends on it; `:ok` when none is held."
  @spec raise_held!() :: :ok
  def raise_held! do
    case release() do
      nil -> :ok
      line -> Mix.raise(line)
    end
  end

  @doc "`:ok`, or `{:environment, :docker, line}` naming the failed command, its first output line and the fix."
  @spec check() :: :ok | {:environment, :docker, String.t()}
  def check do
    case docker() do
      nil ->
        :ok

      docker ->
        with :ok <- run(docker, ["info"]),
             :ok <- volume(docker) do
          :ok
        else
          {:error, command, detail} -> {:environment, :docker, line(command, detail)}
        end
    end
  end

  @doc "Whether a probe volume can be created and removed now; `true` with no `docker`."
  @spec volume_ok?() :: boolean()
  def volume_ok? do
    case docker() do
      nil -> true
      docker -> volume(docker) == :ok
    end
  end

  defp volume(docker) do
    sweep(docker)
    name = @prefix <> System.pid()

    with :ok <- run(docker, ["volume", "create", name]),
         do: run(docker, ["volume", "rm", name])
  end

  # A probe volume a killed run left is removed by its name prefix (design D1).
  defp sweep(docker) do
    case cmd(docker, ["volume", "ls", "-q", "--filter", "name=" <> @prefix]) do
      {:ok, {out, 0}} ->
        for name <- String.split(out, "\n", trim: true),
            String.starts_with?(name, @prefix),
            do: cmd(docker, ["volume", "rm", name])

      _ ->
        :ok
    end
  end

  defp run(docker, args) do
    command = Enum.join(["docker" | args], " ")

    case cmd(docker, args) do
      {:ok, {_out, 0}} -> :ok
      {:ok, {out, status}} -> {:error, command, first_line(out, "exited #{status}")}
      :timeout -> {:error, command, "did not answer within #{div(@timeout_ms, 1000)} s"}
    end
  end

  defp cmd(docker, args) do
    task = Task.async(fn -> System.cmd(docker, args, stderr_to_stdout: true) end)

    case Task.yield(task, @timeout_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> {:ok, result}
      _ -> :timeout
    end
  end

  defp first_line(out, default) do
    case String.split(out, "\n", trim: true) do
      [line | _] -> String.trim(line)
      [] -> default
    end
  end

  defp line(command, detail),
    do: "environment: docker: the Docker VM check failed: `#{command}`: #{detail}; #{@fix}"

  defp docker, do: Config.override(:docker) || System.find_executable("docker")
end
