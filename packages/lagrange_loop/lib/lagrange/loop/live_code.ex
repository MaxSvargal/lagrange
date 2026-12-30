defmodule Lagrange.Loop.LiveCode do
  @moduledoc """
  A run keeps the code it started with (`coding-loop/FR-1948`): at start it
  loads every module it can call, so a later move and compile of the checkout
  never mixes new modules into the running VM. The rest of the product's build
  stays on disk: loaded whole it held 2 GB in each driver.
  """
  @moduledoc tier: :internal

  @doc """
  Loads the modules under `dir` that a run calls and returns how many: those of
  the loop's applications, and each module that their environment or `config`
  names, with the modules it calls.
  """
  @spec preload(Path.t(), term()) :: non_neg_integer()
  def preload(dir, config) do
    prefix = dir |> Path.expand() |> Kernel.<>("/")

    beams =
      for {name, file, loaded?} <- :code.all_available(),
          is_list(file),
          String.starts_with?(List.to_string(file), prefix),
          into: %{},
          do: {name, {file, loaded?}}

    apps = apps(:lagrange_loop, MapSet.new())
    own = for {name, {file, _}} <- beams, app(file) in apps, into: MapSet.new(), do: name
    named = atoms([config | Enum.map(apps, &Application.get_all_env/1)])

    modules =
      for name <- Enum.reduce(named, own, &called(&1, &2, beams)),
          match?({_, false}, beams[name]),
          do: List.to_atom(name)

    # In chunks, so that the binaries of one do not add up to a peak the VM keeps. A module that
    # fails to load here fails on its first call, as it would without the preload.
    modules |> Enum.chunk_every(50) |> Enum.each(&:code.ensure_modules_loaded/1)
    length(modules)
  end

  defp apps(app, seen) do
    if app in seen do
      seen
    else
      _ = Application.load(app)
      Enum.reduce(Application.spec(app, :applications) || [], MapSet.put(seen, app), &apps/2)
    end
  end

  defp app(file), do: file |> Path.split() |> Enum.at(-3) |> String.to_atom()

  defp called(module, seen, beams) do
    name = Atom.to_charlist(module)

    with false <- name in seen,
         {file, _} <- beams[name],
         {:ok, {_, [imports: calls]}} <- :beam_lib.chunks(file, [:imports]) do
      calls
      |> Enum.uniq_by(&elem(&1, 0))
      |> Enum.reduce(MapSet.put(seen, name), &called(elem(&1, 0), &2, beams))
    else
      _ -> seen
    end
  end

  defp atoms(term) when is_atom(term), do: [term]
  defp atoms([head | tail]), do: atoms(head) ++ atoms(tail)
  defp atoms(term) when is_tuple(term), do: term |> Tuple.to_list() |> atoms()
  defp atoms(term) when is_map(term), do: term |> Map.to_list() |> atoms()
  defp atoms(_term), do: []
end
