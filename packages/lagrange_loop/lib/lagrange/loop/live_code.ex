defmodule Lagrange.Loop.LiveCode do
  @moduledoc """
  A run keeps the code it started with (`coding-loop/FR-1948`): at start it
  loads every module of the build, so a later move and compile of the
  checkout never mixes new modules into the running VM.
  """
  @moduledoc tier: :internal

  @doc "Loads every module not yet loaded whose beam lies under `dir`; returns how many."
  @spec preload(Path.t()) :: non_neg_integer()
  def preload(dir) do
    prefix = dir |> Path.expand() |> Kernel.<>("/")

    modules =
      for {name, file, false} <- :code.all_available(),
          is_list(file),
          String.starts_with?(List.to_string(file), prefix),
          do: List.to_atom(name)

    # A module that fails to load here fails on its first call, as it would without the preload.
    _ = :code.ensure_modules_loaded(modules)
    length(modules)
  end
end
