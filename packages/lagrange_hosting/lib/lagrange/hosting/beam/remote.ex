defmodule Lagrange.Hosting.Beam.Remote do
  @moduledoc """
  The SSH link to a remote gateway (`sandbox/FR-280`, design D2). Every call
  names a verb of the gateway's launcher, the forced command its account's
  key is restricted to: `launch` (a sandbox), `sample` (the slice's memory)
  and `ping` (the heartbeat). One multiplexed connection per gateway.
  """

  @timeout_ms 10_000

  @doc "The argv prefix that runs `verb` on `target`'s launcher."
  @spec command(String.t(), String.t()) :: [String.t()]
  def command(target, verb) when is_binary(target) do
    [
      "ssh",
      "-T",
      "-o",
      "BatchMode=yes",
      "-o",
      "ControlMaster=auto",
      "-o",
      "ControlPath=#{control_dir()}/%C",
      "-o",
      "ControlPersist=60",
      "-o",
      "ConnectTimeout=5",
      "-o",
      "UserKnownHostsFile=#{ssh_dir()}/known_hosts",
      "-o",
      "IdentityFile=#{ssh_dir()}/id_ed25519",
      target,
      "--",
      verb
    ]
  end

  @doc "The `exec_via:` a sandbox placed on `target` launches with."
  @spec exec_via(String.t()) :: [String.t()]
  def exec_via(target), do: command(target, "launch")

  @doc "Runs `verb` with `args` on `target`'s launcher and answers its output."
  @spec run(String.t(), [String.t()], timeout()) :: {:ok, String.t()} | {:error, term()}
  def run(target, [verb | args], timeout \\ @timeout_ms) do
    [prog | argv] = command(target, verb) ++ args

    task =
      Task.async(fn ->
        System.cmd(prog, argv, stderr_to_stdout: true)
      end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, {output, 0}} -> {:ok, output}
      {:ok, {output, status}} -> {:error, {:exit, status, String.trim(output)}}
      nil -> {:error, :timeout}
    end
  rescue
    error in ErlangError -> {:error, error.original}
  end

  defp ssh_dir, do: Path.join(System.user_home!(), ".ssh")

  defp control_dir do
    dir = Path.join(System.tmp_dir!(), "lagrange-gateway-ssh")
    File.mkdir_p!(dir)
    dir
  end
end
