defmodule Lagrange.Loop.ServiceManagerStub do
  @moduledoc """
  A service manager for tests (`coding-loop/FR-141`, `coding-loop/FR-142`):
  `systemctl`, `launchctl` and `loginctl` stubs that record every call,
  and a reader that starts a written systemd user unit the way the
  manager would, with the unit's working directory, command and
  environment and nothing of the caller's.
  """

  import LagrangeTestKit.Env, only: [with_env: 1]

  @doc "Writes the recording stubs into `dir/bin`; `%{bin:, calls:}`."
  def install!(dir) do
    bin = Path.join(dir, "bin")
    calls = Path.join(dir, "service_manager_calls")
    File.mkdir_p!(bin)

    for manager <- ~w(systemctl launchctl loginctl) do
      stub = Path.join(bin, manager)
      File.write!(stub, "#!/bin/sh\necho \"#{manager} $*\" >> #{calls}\n")
      File.chmod!(stub, 0o755)
    end

    %{bin: bin, calls: calls}
  end

  @doc "The calls the stubs recorded, one line each."
  def calls(%{calls: calls}) do
    case File.read(calls) do
      {:ok, body} -> String.split(body, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  @doc """
  The systemd user unit at `path`: `%{working_directory:, exec:, env:,
  env_file:}`, `exec` split on spaces and `env` the `Environment=` pairs.
  """
  def unit(path) do
    directives =
      for line <- path |> File.read!() |> String.split("\n"),
          [k, v] <- [String.split(line, "=", parts: 2)],
          do: {k, v}

    env =
      for {"Environment", v} <- directives, into: %{} do
        [name, value] = v |> String.trim("\"") |> String.split("=", parts: 2)
        {name, value}
      end

    %{
      working_directory: one(directives, "WorkingDirectory"),
      exec: directives |> one("ExecStart") |> String.split(" "),
      env: env,
      env_file: directives |> one("EnvironmentFile") |> optional_file()
    }
  end

  @doc """
  Starts `unit` as the service manager would: its `Environment=` pairs
  replace the caller's, then `command` runs with the unit.
  """
  def start(unit, command) do
    with_env(unit.env)
    command.(unit)
  end

  defp one(directives, key) do
    [value] = for {^key, v} <- directives, do: v
    value
  end

  defp optional_file("-" <> path), do: path
  defp optional_file(path), do: path
end
