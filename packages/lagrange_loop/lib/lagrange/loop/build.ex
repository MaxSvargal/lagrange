defmodule Lagrange.Loop.Build do
  @moduledoc """
  The Lagrange commit this code was compiled from (`coding-loop/FR-10316`): the
  `HEAD` of the framework checkout its sources sit in, read at compile time and
  compiled again when that `HEAD` moves. Mix compiles a package in the package's
  own directory, so the directory is never part of the code: a build made in the
  next tree and swapped in (`Lagrange.Loop.NextBuild`) asks about its own sources.
  """
  @moduledoc tier: :internal

  Module.register_attribute(__MODULE__, :commit, persist: true)
  @commit Lagrange.Loop.Git.commit(File.cwd!(), "HEAD")

  @doc "The compiled commit; for sources outside git, what `outside_git` returns."
  @spec commit((-> String.t() | nil)) :: String.t() | nil
  if @commit do
    def commit(_outside_git \\ fn -> nil end), do: @commit
  else
    def commit(outside_git \\ fn -> nil end), do: outside_git.()
  end

  @doc """
  Whether `module`'s object file on disk is the loaded code compiled in another
  directory: `on_disk`, the commit of the build on disk, is the loaded one, and
  only the source's path moved. Spark and `__ENV__` write that path into the
  code, so its digest differs. An edit in place keeps the path and is no such file.
  """
  @spec moved?(module(), String.t() | nil) :: boolean()
  def moved?(module, on_disk \\ on_disk()) do
    on_disk != nil and on_disk == commit() and
      chunk(module, :compile_info)[:source] not in [nil, module.module_info(:compile)[:source]]
  end

  defp on_disk, do: List.first(chunk(__MODULE__, :attributes)[:commit] || [])

  defp chunk(module, name) do
    with file when is_list(file) <- :code.which(module),
         {:ok, {_, [{^name, found}]}} <- :beam_lib.chunks(file, [name]),
         do: found,
         else: (_ -> [])
  end

  @doc false
  def __mix_recompile__?, do: Lagrange.Loop.Git.commit(File.cwd!(), "HEAD") != @commit
end
