defmodule Gatehouse.Bookkeeping.Attributes do
  @moduledoc """
  Every tracked ceiling and baseline merges with the `bookkeeping` driver
  (`verification/FR-051`): `git check-attr merge` reads `bookkeeping` for
  each file a `bookkeeping: [kinds:]` glob selects.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Bookkeeping, Finding}

  @driver "bookkeeping"

  @impl true
  def findings(root) do
    settings = Bookkeeping.settings(root)

    for path <- uncovered(root, settings) do
      %Finding{
        rule: "bookkeeping",
        file: path,
        message:
          "git would merge it as text, not by row key: add `#{line(path, settings)}` " <>
            "to .gitattributes, then register the driver in this clone"
      }
    end
  end

  @doc "The tracked ceilings and baselines under `root` that git would not merge with the driver."
  def uncovered(root, settings \\ nil) do
    settings = settings || Bookkeeping.settings(root)

    {listing, 0} =
      System.cmd("git", ["ls-files", "-z", "--" | Bookkeeping.pathspecs(settings)], cd: root)

    case String.split(listing, <<0>>, trim: true) do
      [] ->
        []

      paths ->
        {out, 0} = System.cmd("git", ["check-attr", "-z", "merge", "--" | paths], cd: root)

        out
        |> String.split(<<0>>, trim: true)
        |> Enum.chunk_every(3)
        |> Enum.reject(fn [_path, _attr, value] -> value == @driver end)
        |> Enum.map(&hd/1)
    end
  end

  @doc "The `.gitattributes` line of each glob in a `kinds:` keyword."
  def lines(kinds) do
    kinds |> Enum.flat_map(&elem(&1, 1)) |> Enum.map(&line/1) |> Enum.uniq()
  end

  defp line(path, settings) do
    settings.globs |> Enum.find(path, &Gatehouse.Glob.match?(&1, path)) |> line()
  end

  defp line(glob), do: "#{String.replace_prefix(glob, "**/", "")} merge=#{@driver}"
end
