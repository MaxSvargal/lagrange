defmodule Gatehouse.HeavyRun.RawIO do
  @moduledoc """
  A heavy run's output through this process's standard I/O as the bytes the
  run printed, whole UTF-8 or not (`testing/FR-1239`, `testing/FR-1240`).
  """
  @moduledoc tier: :internal

  @spec write(binary()) :: :ok
  def write(data), do: raw(fn -> IO.binwrite(data) end)

  @spec read() :: IO.nodata() | binary()
  def read, do: raw(fn -> IO.binread(:stdio, :eof) end)

  defp raw(fun) do
    encoding = :io.getopts()[:encoding]
    :ok = :io.setopts(encoding: :latin1)

    try do
      fun.()
    after
      :ok = :io.setopts(encoding: encoding)
    end
  end
end
