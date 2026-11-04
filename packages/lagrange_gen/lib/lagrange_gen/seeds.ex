defmodule LagrangeGen.Seeds do
  @moduledoc """
  The seeds of an application, one part per generator:
  each writes `priv/repo/seeds/<name>.exs`, and `priv/repo/seeds.exs` runs
  every part in name order.
  """
  @moduledoc tier: :public

  @path "priv/repo/seeds.exs"
  @dir "priv/repo/seeds"

  def path, do: @path

  @doc "Where the part `name` is written."
  def part(name), do: Path.join(@dir, name <> ".exs")

  @doc "The `seeds.exs` that runs every part."
  def loader do
    """
    for part <- __DIR__ |> Path.join("seeds/*.exs") |> Path.wildcard() |> Enum.sort() do
      Code.eval_file(part)
    end
    """
  end

  if Code.ensure_loaded?(Igniter) do
    @doc """
    Writes the part `name` once, and makes `seeds.exs` the loader. A
    `seeds.exs` that is not the loader yet becomes the part `app`.
    """
    def put(igniter, name, source) do
      igniter
      |> ensure_loader()
      |> LagrangeGen.create_once(part(name), source)
    end

    defp ensure_loader(igniter) do
      cond do
        not Igniter.exists?(igniter, @path) ->
          Igniter.create_new_file(igniter, @path, loader())

        loader?(igniter) ->
          igniter

        true ->
          igniter
          |> Igniter.move_file(@path, part("app"))
          |> Igniter.create_new_file(@path, loader())
      end
    end

    defp loader?(igniter) do
      igniter
      |> Igniter.include_existing_file(@path)
      |> Map.fetch!(:rewrite)
      |> Rewrite.source!(@path)
      |> Rewrite.Source.get(:content)
      |> String.contains?("seeds/*.exs")
    end
  end
end
