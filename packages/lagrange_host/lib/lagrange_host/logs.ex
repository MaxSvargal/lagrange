defmodule LagrangeHost.Logs do
  @moduledoc """
  The ssh command `host.logs` runs (`deployment/FR-079`). The unit and the time are
  checked before they reach the remote shell.
  """

  @unit ~r/\A[A-Za-z0-9_.@:\-]+\z/
  @since ~r/\A[0-9A-Za-z :.+\-]+\z/

  @spec command(String.t(), String.t() | nil, String.t() | nil) ::
          {:ok, {String.t(), [String.t()]}} | {:error, String.t()}
  def command(ssh, unit, since) do
    with :ok <- check(unit, @unit, "unit"), :ok <- check(since, @since, "--since") do
      remote =
        ["journalctl", "--no-pager"] ++
          if(unit, do: ["-u", unit], else: []) ++
          if(since, do: ["--since", "'" <> since <> "'"], else: [])

      {:ok, {"ssh", [ssh, Enum.join(remote, " ")]}}
    end
  end

  defp check(nil, _, _), do: :ok

  defp check(value, regex, what) do
    if Regex.match?(regex, value),
      do: :ok,
      else: {:error, "#{what} #{inspect(value)} is not accepted"}
  end
end
