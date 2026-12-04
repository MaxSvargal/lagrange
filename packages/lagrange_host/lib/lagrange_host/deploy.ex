defmodule LagrangeHost.Deploy do
  @moduledoc """
  Runs a command and keeps its whole output on the workstation as well as on the
  terminal (`deployment/FR-081`), as `host.deploy` does for the push deploy.
  """

  @doc "`~/.local/state/lagrange/deploys/<UTC>-<sha>.log`, or the same under `state`."
  @spec log_path(String.t(), DateTime.t(), Path.t()) :: Path.t()
  def log_path(sha, now \\ DateTime.utc_now(), state \\ default_state()) do
    stamp = Calendar.strftime(now, "%Y%m%dT%H%M%SZ")
    Path.join([state, "deploys", "#{stamp}-#{sha}.log"])
  end

  @doc """
  Runs `exe` with `args`, copying its output to `log` and to the terminal (`:device`,
  `:stdio` by default); returns its exit status.
  """
  @spec tee(String.t(), [String.t()], Path.t(), keyword()) :: non_neg_integer()
  def tee(exe, args, log, opts \\ []) do
    File.mkdir_p!(Path.dirname(log))
    path = System.find_executable(exe) || exe
    # ⚠️ A port takes its environment as charlists only, so a string pair raises.
    env = for {k, v} <- Keyword.get(opts, :env, []), do: {to_charlist(k), to_charlist(v)}

    port =
      Port.open(
        {:spawn_executable, path},
        [:binary, :exit_status, :stderr_to_stdout, args: args, env: env] ++
          Keyword.take(opts, [:cd])
      )

    device = Keyword.get(opts, :device, :stdio)
    File.open!(log, [:write], fn file -> pump(port, file, device) end)
  end

  defp pump(port, file, device) do
    receive do
      {^port, {:data, data}} ->
        IO.write(device, data)
        IO.binwrite(file, data)
        pump(port, file, device)

      {^port, {:exit_status, status}} ->
        status
    end
  end

  defp default_state, do: Path.join(System.user_home!(), ".local/state/lagrange")
end
