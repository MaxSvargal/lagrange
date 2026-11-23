defmodule Gatehouse.Tests.HostEnvironment do
  @moduledoc """
  The environment a gate run ran in, recorded with each pass, and the fields
  that differ from another run's (`testing/FR-1500`). Variable names only,
  never values.
  """
  @moduledoc tier: :public

  @executables ~w(docker git node npm psql ssh)

  @doc "The environment of this machine, a map of plain terms."
  def capture(root) do
    path = executables()

    %{
      os: :os.type() |> elem(1) |> Atom.to_string(),
      arch: :erlang.system_info(:system_architecture) |> to_string(),
      schedulers: System.schedulers(),
      elixir: System.version(),
      otp: :erlang.system_info(:otp_release) |> to_string(),
      env_names: System.get_env() |> Map.keys() |> Enum.sort(),
      executables: for(name <- path, System.find_executable(name), do: name) |> Enum.sort(),
      dotenv: File.regular?(Path.join(root, ".env")),
      docker_rootless: docker_rootless(System.find_executable("docker"))
    }
  end

  @doc "The lines naming each field of `this` that differs from the passing machine's `recorded`."
  def differences(recorded, this) do
    scalars =
      for key <- [:os, :arch, :schedulers, :elixir, :otp, :dotenv, :docker_rootless],
          Map.get(recorded, key) != Map.get(this, key),
          do:
            "#{key} is #{inspect(Map.get(this, key))} here, " <>
              "#{inspect(Map.get(recorded, key))} on the passing machine"

    scalars ++
      sets(:env_names, "environment variable", recorded, this) ++
      sets(:executables, "executable on PATH", recorded, this)
  end

  defp sets(key, label, recorded, this) do
    was = MapSet.new(Map.get(recorded, key, []))
    now = MapSet.new(Map.get(this, key, []))

    for {only, names} <- [
          {"the passing machine", MapSet.difference(was, now)},
          {"this machine", MapSet.difference(now, was)}
        ],
        names != MapSet.new(),
        do: "#{label} set only on #{only}: #{names |> Enum.sort() |> Enum.join(", ")}"
  end

  defp executables, do: Application.get_env(:gatehouse, :host_executables, @executables)

  defp docker_rootless(nil), do: :no_docker

  defp docker_rootless(docker) do
    task =
      Task.async(fn ->
        case System.cmd(docker, ["info", "--format", "{{.SecurityOptions}}"],
               stderr_to_stdout: true
             ) do
          {out, 0} -> out =~ "rootless"
          _ -> :unknown
        end
      end)

    case Task.yield(task, 5_000) || Task.shutdown(task) do
      {:ok, result} -> result
      _ -> :unknown
    end
  rescue
    _ -> :unknown
  end
end
