defmodule Mix.Tasks.LagrangeGen.CheckComments do
  use Boundary, classify_to: LagrangeGen
  @shortdoc "Refuses base-template comments that speak about the generator"

  @moduledoc """
  A base template's comments land in the generated application, where the
  agent editing it reads them, so each one states a rule for that
  application (`platform/FR-217`). A comment fails when it names
  materialization or the scaffold, matches a `--forbid` pattern, or repeats
  a line of at least 30 characters from the `--guide` file.

      mix lagrange_gen.check_comments
      mix lagrange_gen.check_comments --root priv/base --forbid 'Shop\\.' --guide priv/guide.md

  Reads every file under `--root` (default this package's `priv/base`): `#`
  lines in Elixir, YAML, TOML and shell files, `<%# %>` and `<%!-- --%>`
  anywhere, and `//` lines in JavaScript and TypeScript. Each hit prints as
  `path:line: comment`, the path relative to the root. `--forbid` may
  repeat.
  """
  @moduledoc tier: :public

  use Mix.Task

  @switches [root: :string, forbid: :keep, guide: :string]
  @generator [~r/materializ/i, ~r/scaffold/i]
  @hash_comment ~w(.ex .exs .yaml .yml .sh .toml)
  @slash_comment ~w(.js .mjs .ts)
  @shortest_guide_line 30

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: @switches)
    root = Path.expand(opts[:root] || Application.app_dir(:lagrange_gen, "priv/base"))
    forbidden = @generator ++ Enum.map(Keyword.get_values(opts, :forbid), &Regex.compile!/1)
    guide = if opts[:guide], do: guide_lines(opts[:guide]), else: MapSet.new()

    hits =
      for path <- files(root),
          {line, comment} <- comments(path),
          refused?(comment, forbidden, guide),
          do: "#{Path.relative_to(path, root)}:#{line}: #{comment}"

    case hits do
      [] ->
        Mix.shell().info("lagrange_gen.check_comments: every comment speaks to the application")

      hits ->
        Mix.raise("""
        Template comments that speak about the generator, not the application:

        #{Enum.join(hits, "\n")}

        Fix: at each file:line above, rewrite the comment as a one-line rule for
        the application, or delete it.
        """)
    end
  end

  defp files(root) do
    [root, "**", "*"]
    |> Path.join()
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.sort()
  end

  defp comments(path) do
    text = File.read!(path)

    if String.valid?(text) do
      ext = path |> String.replace_suffix(".eex", "") |> Path.extname()

      text
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.map_reduce(false, &comment(&1, &2, ext))
      |> elem(0)
      |> Enum.reject(&is_nil/1)
    else
      []
    end
  end

  # The accumulator is whether a `<%!--` block is open at the line's start.
  defp comment({text, line}, true = _in_block, _ext) do
    case String.split(text, "--%>", parts: 2) do
      [inside, _after] -> {{line, String.trim(inside)}, false}
      [inside] -> {{line, String.trim(inside)}, true}
    end
  end

  defp comment({text, line}, false, ext) do
    cond do
      match = Regex.run(~r/<%!--(.*?)--%>/, text, capture: :all_but_first) ->
        {{line, String.trim(hd(match))}, false}

      match = Regex.run(~r/<%!--(.*)$/, text, capture: :all_but_first) ->
        {{line, String.trim(hd(match))}, true}

      match = Regex.run(~r/<%#(.*?)%>/, text, capture: :all_but_first) ->
        {{line, String.trim(hd(match))}, false}

      ext in @hash_comment and Regex.match?(~r/^\s*#(?!\{)/, text) ->
        {{line, text |> String.trim() |> String.trim_leading("#") |> String.trim()}, false}

      ext in @slash_comment and Regex.match?(~r/^\s*\/\//, text) ->
        {{line, text |> String.trim() |> String.trim_leading("/") |> String.trim()}, false}

      true ->
        {nil, false}
    end
  end

  defp refused?("", _forbidden, _guide), do: false

  defp refused?(comment, forbidden, guide),
    do: Enum.any?(forbidden, &Regex.match?(&1, comment)) or MapSet.member?(guide, comment)

  defp guide_lines(path) do
    case File.read(path) do
      {:ok, text} ->
        text
        |> String.split("\n")
        |> Enum.map(&String.trim/1)
        |> Enum.reject(&(String.length(&1) < @shortest_guide_line or &1 =~ "<%"))
        |> MapSet.new()

      {:error, reason} ->
        Mix.raise("lagrange_gen.check_comments: cannot read --guide #{path}: #{reason}")
    end
  end
end
