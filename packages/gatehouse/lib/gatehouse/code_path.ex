defmodule Gatehouse.CodePath do
  @moduledoc """
  The beam files on the code path, read without loading them. Loading a
  module is a request to the VM's one code server; a gate that loads
  hundreds of modules only to read their names or compile info queues
  behind every other process loading code, which under load passes a
  test's timeout. Reading the beam files asks only the file system.
  """
  @moduledoc tier: :internal

  @doc """
  `%{module name => beam path}` for each beam file on `:code.get_path/0`
  whose name starts with `prefix`, each module (`"Elixir.Foo"`) at the
  first directory that holds it: the file the code server would load.
  """
  @spec beams(String.t()) :: %{String.t() => Path.t()}
  def beams(prefix \\ "") do
    Enum.reduce(:code.get_path(), %{}, fn dir, acc ->
      dir = to_string(dir)

      case File.ls(dir) do
        {:ok, files} ->
          for file <- files,
              String.starts_with?(file, prefix),
              String.ends_with?(file, ".beam"),
              name = binary_part(file, 0, byte_size(file) - 5),
              not Map.has_key?(acc, name),
              into: acc,
              do: {name, Path.join(dir, file)}

        {:error, _} ->
          acc
      end
    end)
  end

  @doc "Whether the beam at `path` exports `name/arity`; false when it cannot be read."
  @spec exports?(Path.t(), atom(), arity()) :: boolean()
  def exports?(path, name, arity) do
    case :beam_lib.chunks(String.to_charlist(path), [:exports]) do
      {:ok, {_, [exports: exports]}} -> {name, arity} in exports
      {:error, _, _} -> false
    end
  end

  @doc """
  `{:ok, info}` with the compile info of the beam at `path`, the term the
  loaded module's `module_info(:compile)` returns; `:error` when it cannot
  be read.
  """
  @spec compile_info(Path.t()) :: {:ok, keyword()} | :error
  def compile_info(path) do
    case :beam_lib.chunks(String.to_charlist(path), [:compile_info]) do
      {:ok, {_, [compile_info: info]}} -> {:ok, info}
      {:error, _, _} -> :error
    end
  end

  @doc "`{:ok, md5}` of the beam at `path`, as the loaded module's `module_info(:md5)`; `:error` when it cannot be read."
  @spec md5(Path.t()) :: {:ok, binary()} | :error
  def md5(path) do
    case :beam_lib.md5(String.to_charlist(path)) do
      {:ok, {_, md5}} -> {:ok, md5}
      {:error, _, _} -> :error
    end
  end
end
