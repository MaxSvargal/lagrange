defmodule Gatehouse.AtomicFile do
  @moduledoc """
  Writes a file whole: the bytes go to a temporary name unique to the call
  in the same directory, then a rename puts them over the path, so a reader
  sees the old file or the new one and two writers never share a temporary.
  """
  @moduledoc tier: :public

  @doc "Writes `bytes` to `path` whole, making its directory first."
  @spec write(Path.t(), iodata()) :: :ok | {:error, File.posix()}
  def write(path, bytes) do
    dir = Path.dirname(path)
    tmp = Path.join(dir, ".#{Path.basename(path)}.#{System.unique_integer([:positive])}.tmp")

    with :ok <- File.mkdir_p(dir),
         :ok <- File.write(tmp, bytes),
         :ok <- File.rename(tmp, path) do
      :ok
    else
      {:error, reason} ->
        File.rm(tmp)
        {:error, reason}
    end
  end

  @doc "As `write/2`, raising `File.Error` when the write fails."
  @spec write!(Path.t(), iodata()) :: :ok
  def write!(path, bytes) do
    with {:error, reason} <- write(path, bytes),
         do: raise(File.Error, reason: reason, action: "write whole", path: path)
  end
end
