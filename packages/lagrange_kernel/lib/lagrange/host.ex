defmodule Lagrange.Host do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Facts about the operating-system process this platform runs as.

  The BEAM has no getuid, so `uid/0` reads `id -u`. A successful read is
  cached in `:persistent_term`; a failed one is not, so a later call retries.
  """

  @key {__MODULE__, :uid}

  @doc "This process's uid as `id -u` prints it, or `:error` when `id` cannot answer."
  @spec uid() :: {:ok, String.t()} | :error
  def uid do
    case :persistent_term.get(@key, nil) do
      nil -> read_uid()
      uid -> {:ok, uid}
    end
  end

  defp read_uid do
    case System.cmd("id", ["-u"], stderr_to_stdout: true) do
      {output, 0} ->
        uid = String.trim(output)
        :persistent_term.put(@key, uid)
        {:ok, uid}

      {_output, _status} ->
        :error
    end
  rescue
    ErlangError -> :error
  end
end
