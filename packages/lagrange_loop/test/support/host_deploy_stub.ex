defmodule Lagrange.Loop.HostDeployStub do
  @moduledoc """
  A stub `mix` for the staging deploy (`coding-loop/FR-142`): it records
  every command with its arguments and answers `host.deploy --json` with
  the deployed digest.
  """

  @digest "4f1c2a9e0b7d"

  @doc "Writes the stub into `dir`; `%{cmd:, calls:}`, `cmd` for the staging tick's `:cmd`."
  def install!(dir) do
    mix = Path.join(dir, "mix")
    calls = Path.join(dir, "calls")
    File.mkdir_p!(dir)

    File.write!(mix, """
    #!/bin/sh
    echo "$*" >> #{calls}
    case "$1" in
      host.deploy) echo '{"status":"ok","item":"digest","detail":"#{@digest}"}' ;;
    esac
    """)

    File.chmod!(mix, 0o755)

    %{
      cmd: fn ["mix" | args], cwd, env -> System.cmd(mix, args, cd: cwd, env: env) end,
      calls: calls
    }
  end

  @doc "The digest the stub answers."
  def digest, do: @digest

  @doc "The commands the stub ran, one line each."
  def calls(%{calls: calls}), do: calls |> File.read!() |> String.split("\n", trim: true)
end
