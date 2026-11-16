if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.RootPin do
    @moduledoc """
    Moves a product's root pin onto `lagrange_source/1` (`platform/FR-271`).
    A literal `{:lagrange, git: URL, ref: REF, ...}` entry of the root
    `mix.exs` becomes `{:lagrange, lagrange_source(git: URL, ref: REF)}`
    and the file gains the function once, so a set `LAGRANGE_PATH` builds
    on that kit checkout as a path dependency and leaves `mix.lock` as it
    was. A pin built from an expression, or one whose build options are not
    `manager: :make, app: false, compile: false`, is left as written and
    named in a notice.
    """

    alias Lagrange.Product.Wiring

    @build [manager: :make, app: false, compile: false]
    @function """
    defp lagrange_source(pin) do
      case System.get_env("LAGRANGE_PATH") do
        nil -> pin ++ [manager: :make, app: false, compile: false]
        path -> [path: path, manager: :make, app: false, compile: false]
      end
    end
    """

    @doc false
    @spec migrate(Igniter.t()) :: Igniter.t()
    def migrate(igniter) do
      if Igniter.exists?(igniter, "mix.exs") do
        igniter = Igniter.include_existing_file(igniter, "mix.exs")

        content =
          igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)

        {updated, notices} = rewrite(content)
        igniter = Enum.reduce(notices, igniter, &Igniter.add_notice(&2, &1))

        if updated == content,
          do: igniter,
          else:
            igniter
            |> Igniter.update_file("mix.exs", &Rewrite.Source.update(&1, :content, updated))
            |> Igniter.format(["mix.exs"])
      else
        igniter
      end
    end

    @doc false
    @spec rewrite(String.t()) :: {String.t(), [String.t()]}
    def rewrite(content) do
      with {:ok, ast} <- Sourceror.parse_string(content),
           {patches, notices} = Enum.reduce(Wiring.root_pins(ast), {[], []}, &entry/2),
           {:ok, defined} <- define(content, ast, patches) do
        {Sourceror.patch_string(defined, patches), Enum.reverse(notices)}
      else
        {:error, _parse} -> {content, []}
        {:unplaced, line} -> {content, [notice(line)]}
      end
    end

    defp entry({:literal, node, pairs}, {patches, notices}) do
      {build, pin} = Enum.split_with(pairs, &(key(&1) in Keyword.keys(@build)))

      if Enum.all?(build, fn {key, value} -> literal(value) == {:ok, @build[literal!(key)]} end),
        do: {[%{range: Sourceror.get_range(node), change: pinned(pin)} | patches], notices},
        else: {patches, [notice(Sourceror.get_line(node)) | notices]}
    end

    defp entry({:unread, node}, {patches, notices}),
      do: {patches, [notice(Sourceror.get_line(node)) | notices]}

    defp pinned(pairs),
      do:
        "{:lagrange, lagrange_source(" <>
          Enum.map_join(pairs, ", ", fn {key, value} ->
            "#{literal!(key)}: #{Sourceror.to_string(value)}"
          end) <> ")}"

    defp key({key, _value}), do: literal!(key)

    defp literal({:__block__, _, [value]}), do: {:ok, value}
    defp literal(_value), do: :error

    defp literal!({:__block__, _, [value]}), do: value

    # The function goes before the `end` of the module holding the first
    # rewritten pin, below which no patch reaches, unless the file defines it.
    defp define(content, _ast, []), do: {:ok, content}

    defp define(content, ast, [%{range: range} | _]) do
      cond do
        defines?(ast) ->
          {:ok, content}

        module = holding(ast, range.start[:line]) ->
          [line: line, column: column] = Keyword.take(module_end(module), [:line, :column])
          indent = String.duplicate(" ", column + 1)
          body = @function |> String.split("\n", trim: true) |> Enum.map(&(indent <> &1))
          {before, rest} = content |> String.split("\n") |> Enum.split(line - 1)
          {:ok, Enum.join(before ++ ["" | body] ++ rest, "\n")}

        true ->
          {:unplaced, range.start[:line]}
      end
    end

    defp defines?(ast) do
      Enum.any?(Macro.prewalker(ast), fn
        {kind, _, [{:lagrange_source, _, [_pin]} | _]} when kind in [:def, :defp] ->
          true

        {kind, _, [{:when, _, [{:lagrange_source, _, [_pin]} | _]} | _]}
        when kind in [:def, :defp] ->
          true

        _node ->
          false
      end)
    end

    defp holding(ast, line) do
      Enum.find(Macro.prewalker(ast), fn
        {:defmodule, meta, _args} = node ->
          meta[:end] != nil and Sourceror.get_range(node).start[:line] <= line and
            meta[:end][:line] > line

        _node ->
          false
      end)
    end

    defp module_end({:defmodule, meta, _args}), do: meta[:end]

    defp notice(line),
      do:
        "mix.exs:#{line} pins :lagrange in a form the upgrade does not " <>
          "rewrite, so LAGRANGE_PATH never reaches it. Write it as " <>
          "{:lagrange, lagrange_source(git: URL, ref: REF)} and define in the same module:\n\n" <>
          @function
  end
end
