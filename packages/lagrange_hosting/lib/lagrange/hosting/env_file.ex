defmodule Lagrange.Hosting.EnvFile do
  @moduledoc """
  A workspace's environment file during a rename window (`deployment/FR-121`):
  written under its new and old names, owner-only from before it holds a value,
  and sourced from the new name first.
  """
  @moduledoc tier: :internal

  @doc "The shell that sources `new`, or else `old`, or else nothing."
  @spec source_optional(String.t(), String.t(), String.t()) :: String.t()
  def source_optional(workspace, new, old) do
    "if [ -f #{workspace}/#{new} ]; then #{source(workspace, new)}; " <>
      "elif [ -f #{workspace}/#{old} ]; then #{source(workspace, old)}; fi"
  end

  defp source(workspace, name) do
    path = "#{workspace}/#{name}"

    "[ -r #{path} ] || { echo 'environment file #{path} is not readable' >&2; exit 2; }; . #{path}"
  end

  @doc "Writes `text` to `new` and `old` in `workspace`. Returns the path of `new`."
  @spec write(String.t(), String.t(), String.t(), iodata()) ::
          {:ok, String.t()} | {:error, File.posix()}
  def write(workspace, new, old, text) do
    path = Path.join(workspace, new)

    with :ok <- write_private(path, text),
         :ok <- write_private(Path.join(workspace, old), text) do
      {:ok, path}
    end
  end

  defp write_private(path, text) do
    with :ok <- File.touch(path),
         :ok <- File.chmod(path, 0o600),
         do: File.write(path, text)
  end

  @doc "A start's failure: its exit status, and the unreadable-file line when stderr holds one, never other output."
  @spec would_not_start(non_neg_integer(), String.t() | nil) :: tuple()
  def would_not_start(status, stderr) do
    case Regex.run(~r/^environment file .+ is not readable$/m, stderr || "") do
      [detail] -> {:app_would_not_start, status, detail}
      nil -> {:app_would_not_start, status}
    end
  end
end
