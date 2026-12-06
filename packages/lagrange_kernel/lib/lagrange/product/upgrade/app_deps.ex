if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.AppDeps do
    @moduledoc """
    Writes each Lagrange package of an app `mix.exs` as one call,
    `{:name, lagrange(:name)}`, followed by the options the line had
    (`platform/FR-318`). A line with `env: Mix.env()` takes the helper's env;
    a line with no `env:` drops it, and any other `env:` is set as written,
    so each dep resolves as before. Both hand
    forms are rewritten, `path: "\#{@lagrange}/packages/name"` and
    `path: lagrange("name")`; the attribute that held the checkout goes once
    nothing reads it. A Lagrange line whose path the step cannot read stays
    and is named in a notice with its file and line.
    """

    @attribute ~r/^"\#\{@(\w+)\}\/packages\/(\w+)"$/
    @call ~r/^lagrange\((?:"|:)(\w+)"?\)$/

    @doc false
    @spec migrate(Igniter.t()) :: Igniter.t()
    def migrate(igniter) do
      for path <- mix_files(igniter), Igniter.exists?(igniter, path), reduce: igniter do
        igniter ->
          igniter = Igniter.include_existing_file(igniter, path)
          content = igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)
          {updated, notices} = rewrite(path, content)
          igniter = Enum.reduce(notices, igniter, &Igniter.add_notice(&2, &1))

          if updated == content,
            do: igniter,
            else:
              igniter
              |> Igniter.update_file(path, &Rewrite.Source.update(&1, :content, updated))
              |> Igniter.format([path])
      end
    end

    defp mix_files(igniter) do
      paths =
        if igniter.assigns[:test_mode?],
          do: Map.keys(igniter.assigns[:test_files]),
          else:
            Path.wildcard("mix.exs") ++
              Path.wildcard("{apps,ops}/*/mix.exs") ++ Path.wildcard("ops/mix.exs")

      paths
      |> Enum.filter(&(&1 =~ ~r{^((apps/[^/]+|ops)/)?mix\.exs$}))
      |> Enum.uniq()
      |> Enum.sort()
    end

    @doc false
    @spec rewrite(String.t(), String.t()) :: {String.t(), [String.t()]}
    def rewrite(path, content) do
      with {:ok, ast} <- Sourceror.parse_string(content),
           {patches, notices} = Enum.reduce(deps(ast), {[], []}, &entry(path, &1, &2)),
           [_ | _] <- patches do
        patched = Sourceror.patch_string(content, patches)
        {finish(path, patched), Enum.reverse(notices)}
      else
        _none -> {content, notices_of(path, content)}
      end
    end

    defp notices_of(path, content) do
      with {:ok, ast} <- Sourceror.parse_string(content) do
        {_patches, notices} = Enum.reduce(deps(ast), {[], []}, &entry(path, &1, &2))
        Enum.reverse(notices)
      else
        _ -> []
      end
    end

    defp deps(ast) do
      for {:__block__, _, [{{:__block__, _, [name]}, opts}]} = node <- Macro.prewalker(ast),
          is_atom(name),
          opts = options(opts),
          do: {name, node, opts}
    end

    defp options({:__block__, _, [list]}) when is_list(list), do: options(list)

    defp options(list) when is_list(list) and list != [] do
      if Enum.all?(list, &match?({{:__block__, _, [key]}, _} when is_atom(key), &1)), do: list
    end

    defp options(_other), do: nil

    defp entry(path, {name, node, opts}, {patches, notices}) do
      name_text = Atom.to_string(name)

      case read(opts) do
        :none ->
          {patches, notices}

        {:ok, package} when package == name_text ->
          {[%{range: Sourceror.get_range(node), change: line(name, opts)} | patches], notices}

        _unread ->
          if lagrange_name?(name),
            do: {patches, [notice(path, Sourceror.get_line(node), name) | notices]},
            else: {patches, notices}
      end
    end

    defp read(opts) do
      case Enum.find(opts, &match?({{:__block__, _, [:path]}, _}, &1)) do
        nil ->
          :none

        {_key, value} ->
          text = Sourceror.to_string(value)

          cond do
            match = Regex.run(@attribute, text) -> {:ok, Enum.at(match, 2)}
            match = Regex.run(@call, text) -> {:ok, Enum.at(match, 1)}
            match?({:__block__, _, [binary]} when is_binary(binary), value) -> :none
            true -> :unread
          end
      end
    end

    defp line(name, opts) do
      rest =
        for {{:__block__, _, [key]}, value} <- opts,
            key not in [:path, :env],
            do: "#{key}: #{Sourceror.to_string(value)}"

      call = env_call(name, Enum.find(opts, &match?({{:__block__, _, [:env]}, _}, &1)))

      case rest do
        [] -> "{:#{name}, #{call}}"
        rest -> "{:#{name}, #{call} ++ [#{Enum.join(rest, ", ")}]}"
      end
    end

    defp env_call(name, nil), do: "Keyword.delete(lagrange(:#{name}), :env)"

    defp env_call(name, {_key, value}) do
      case Sourceror.to_string(value) do
        "Mix.env()" -> "lagrange(:#{name})"
        text -> "Keyword.put(lagrange(:#{name}), :env, #{text})"
      end
    end

    defp lagrange_name?(name), do: name |> Atom.to_string() |> String.starts_with?("lagrange")

    defp notice(path, line, name),
      do:
        "#{path}:#{line} takes :#{name} from a path the upgrade does not read. " <>
          "Write it as {:#{name}, lagrange(:#{name})}, plus options of its own."

    defp finish(path, patched) do
      patched |> drop_attributes() |> define(path) |> tidy()
    end

    defp tidy(content), do: Regex.replace(~r/\n(?:[ \t]*\n){2,}/, content, "\n\n")

    defp drop_attributes(content) do
      {:ok, ast} = Sourceror.parse_string(content)

      patches =
        for {:@, _, [{name, _, [_value]}]} = node <- Macro.prewalker(ast),
            is_atom(name),
            length(Regex.scan(~r/@#{name}\b/, content)) == 1,
            name_holds_checkout?(node),
            do: %{range: Sourceror.get_range(node), change: ""}

      Sourceror.patch_string(content, patches)
    end

    defp name_holds_checkout?(node), do: Sourceror.to_string(node) =~ "lagrange"

    defp define(content, path) do
      if content =~ ~r/defp lagrange\(\w+\) do\n.*\[path:/s or content =~ "env: Mix.env()]",
        do: content,
        else: content |> remove_old() |> insert(path)
    end

    defp remove_old(content) do
      {:ok, ast} = Sourceror.parse_string(content)

      patches =
        for {:defp, _, [{:lagrange, _, [_arg]} | _]} = node <- Macro.prewalker(ast),
            do: %{range: Sourceror.get_range(node), change: ""}

      Sourceror.patch_string(content, patches)
    end

    defp insert(content, path) do
      up =
        path
        |> Path.dirname()
        |> Path.split()
        |> Enum.reject(&(&1 == "."))
        |> Enum.map(fn _ -> ".." end)

      checkout = Path.join(up ++ ["deps", "lagrange"])

      function = """

        defp lagrange(name) do
          checkout =
            System.get_env("LAGRANGE_PATH") || Path.expand("#{checkout}", __DIR__)

          [path: Path.join([checkout, "packages", Atom.to_string(name)]), env: Mix.env()]
        end
      """

      String.replace(content, ~r/\nend\s*\z/, function <> "end\n")
    end
  end
end
