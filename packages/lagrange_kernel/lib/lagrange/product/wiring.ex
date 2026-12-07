defmodule Lagrange.Product.Wiring do
  @moduledoc """
  Each place a product knows the framework checkout beyond resolving its
  dependencies (`platform/FR-079`): a `lagrange.exs`, an evaluation of it or
  another use of its path in any source file, a config import from outside
  the product's `config/` other than a package's `priv/` file found through
  `Mix.Project.deps_paths/0`, and a test helper naming a package's migrations
  directory. `findings/1` adds each `config/*.exs` line that reads
  `LAGRANGE_PATH` or builds a path into `deps/lagrange/packages` and each
  stylesheet line under `assets/` that names that path (`platform/FR-331`),
  a suite on the kit whose `test` alias starts the application
  (`testing/FR-920`), a root pin written as a literal git dependency
  (`platform/FR-271`) and the product's departures from the standard shape
  (`platform/FR-093`).
  """

  @skipped ~w(deps _build node_modules)
  @code ~w(.ex .exs)
  @prose ~w(.md .yml .yaml .txt)
  @migrations ~r/lagrange_\w+\/(?:priv\/repo|dev\/standalone)|packages\[:lagrange_\w+\]|dev\/standalone\/migrations/

  @literal_pin "pins :lagrange as a literal git dependency, which LAGRANGE_PATH never reaches; " <>
                 "write it as {:lagrange, lagrange_source(git: URL, ref: REF)}, as " <>
                 "`mix lagrange_kernel.upgrade` does"

  @checkout_packages "deps/lagrange/packages"
  @config_path_form "names the framework checkout; reach the package through " <>
                      "Mix.Project.deps_paths()[:PACKAGE] (platform/FR-321)"
  @stylesheet_path_form "names the framework checkout; " <>
                          ~s(@import "./lagrange_sources.css"; and run ) <>
                          "mix lagrange_web_kit.sources (platform/FR-321)"

  @type finding :: {path :: String.t(), line :: pos_integer(), message :: String.t()}

  @doc """
  The findings in the product at `root`, by path and line. Options go to
  `Lagrange.Product.Shape.findings/2`.
  """
  @spec findings(Path.t(), keyword()) :: [finding()]
  def findings(root, opts \\ []) do
    named = Enum.flat_map(sources(root), &file_findings(&1, File.read!(Path.join(root, &1))))
    lines = MapSet.new(named, fn {path, line, _message} -> {path, line} end)

    checkout(root) ++
      named ++
      Enum.reject(path_forms(root), &MapSet.member?(lines, {elem(&1, 0), elem(&1, 1)})) ++
      dependency_forms(root) ++
      starting_suites(root) ++
      root_pin(root) ++
      Lagrange.Product.Shape.findings(root, opts)
  end

  defp path_forms(root) do
    configs =
      for path <- root |> Path.join("config/*.exs") |> Path.wildcard() |> Enum.sort(),
          {text, line} <- path |> File.read!() |> numbered(),
          text =~ "LAGRANGE_PATH" or text =~ @checkout_packages,
          do: {Path.relative_to(path, root), line, @config_path_form}

    stylesheets =
      for path <- sources(root, [".css"]),
          "assets" in Path.split(path),
          Path.basename(path) != "lagrange_sources.css",
          {text, line} <- root |> Path.join(path) |> File.read!() |> numbered(),
          text =~ @checkout_packages,
          do: {path, line, @stylesheet_path_form}

    configs ++ stylesheets
  end

  @hand_path "takes a package from a path into the checkout; write it as {:PACKAGE, lagrange(:PACKAGE)} (platform/FR-318)"
  @hand_env "writes an env beside lagrange(...); lagrange/1 sets env: Mix.env() itself, so " <>
              "write {:PACKAGE, lagrange(:PACKAGE)} (platform/FR-318)"

  defp dependency_forms(root) do
    for path <- sources(root, [".exs"]),
        Path.basename(path) == "mix.exs",
        {:ok, ast} <- [parse(File.read!(Path.join(root, path)))],
        node <- Macro.prewalker(ast),
        message = dependency_form(node),
        do: {path, line(node), message}
  end

  defp dependency_form({:__block__, _, [{{:__block__, _, [name]}, value}]})
       when is_atom(name) and name != :lagrange do
    cond do
      checkout_path_option?(value) -> form(@hand_path, name)
      env_beside_call?(value) -> form(@hand_env, name)
      true -> nil
    end
  end

  defp dependency_form(_node), do: nil

  defp form(message, name), do: String.replace(message, "PACKAGE", Atom.to_string(name))

  defp checkout_path_option?(opts) when is_list(opts) do
    Enum.any?(opts, fn
      {{:__block__, _, [:path]}, value} ->
        text = Macro.to_string(value)
        text =~ "deps/lagrange" or text =~ "@lagrange" or text =~ "lagrange("

      _other ->
        false
    end)
  end

  defp checkout_path_option?(_value), do: false

  defp env_beside_call?({:++, _, [{:lagrange, _, args}, opts]}) when is_list(args),
    do: match?({:__block__, _, [list]} when is_list(list), opts) and env_key?(opts)

  defp env_beside_call?(_value), do: false

  defp env_key?({:__block__, _, [list]}),
    do: Enum.any?(list, &match?({{:__block__, _, [:env]}, _}, &1))

  defp root_pin(root) do
    with {:ok, source} <- File.read(Path.join(root, "mix.exs")),
         {:ok, ast} <- parse(source) do
      for {:literal, node, _pairs} <- root_pins(ast),
          do: {"mix.exs", line(node), @literal_pin}
    else
      _none -> []
    end
  end

  @doc """
  Each `{:lagrange, ...}` tuple of a root `mix.exs` parsed by `parse/1` or
  Sourceror: `{:literal, node, pairs}` for a git pin written as a keyword
  list, and `{:unread, node}` for one built from an expression other than
  `lagrange_source/1` (`platform/FR-271`).
  """
  @spec root_pins(Macro.t()) :: [
          {:literal, Macro.t(), [{Macro.t(), Macro.t()}]} | {:unread, Macro.t()}
        ]
  def root_pins(ast) do
    for node <- Macro.prewalker(ast), pin = pin(node), do: pin
  end

  defp pin({:__block__, _, [{{:__block__, _, [:lagrange]}, value}]} = node) do
    case value do
      {:__block__, _, [pairs]} when is_list(pairs) -> literal(node, pairs)
      pairs when is_list(pairs) -> literal(node, pairs)
      {:lagrange_source, _, args} when is_list(args) -> nil
      {:__block__, _, _literal} -> nil
      {_form, _meta, _args} -> {:unread, node}
      _other -> nil
    end
  end

  defp pin(_node), do: nil

  defp literal(node, pairs) do
    if Enum.any?(pairs, &match?({{:__block__, _, [:git]}, _}, &1)),
      do: {:literal, node, pairs}
  end

  defp starting_suites(root) do
    for glob <- ["test/test_helper.exs", Path.join(["apps", "*", "test/test_helper.exs"])],
        helper <- Path.wildcard(Path.join(root, glob)),
        reaches_kit?(File.read!(helper)),
        project = helper |> Path.dirname() |> Path.dirname(),
        mix = Path.join(project, "mix.exs"),
        File.regular?(mix),
        not no_start?(File.read!(mix)) do
      {Path.relative_to(mix, root), 1,
       ~s(has no `test` alias passing `--no-start`; the database comes up first with `test: "test --no-start"`, or a function it names handing `--no-start` to `Mix.Task.run` or `Mix.Task.rerun`)}
    end
  end

  # A helper on plain ExUnit needs its application started, so `--no-start` would break it.
  defp reaches_kit?(helper), do: helper =~ "LagrangeTestKit" or helper =~ "Code.require_file"

  # A `test` alias passes `--no-start` in its command, or in the arguments a function the alias
  # names hands to `Mix.Task.run` or `Mix.Task.rerun`.
  @doc false
  @spec no_start?(String.t()) :: boolean()
  def no_start?(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} ->
        Enum.any?(Macro.prewalker(ast), fn
          {:test, value} ->
            Macro.to_string(value) =~ "--no-start" or
              Enum.any?(captures(value), &function_passes_no_start?(ast, &1))

          _node ->
            false
        end)

      {:error, _reason} ->
        false
    end
  end

  defp captures(value) do
    for {:&, _, [{:/, _, [{name, _, context}, arity]}]} <- List.wrap(value),
        is_atom(name) and is_atom(context),
        do: {name, arity}
  end

  defp function_passes_no_start?(ast, {name, arity}) do
    Enum.any?(Macro.prewalker(ast), fn
      {kind, _, [head, [{:do, body} | _]]} when kind in [:def, :defp] ->
        defines?(head, name, arity) and runs_with_no_start?(body)

      _node ->
        false
    end)
  end

  defp defines?({:when, _, [head, _guard]}, name, arity), do: defines?(head, name, arity)
  defp defines?({name, _, args}, name, arity) when is_list(args), do: length(args) == arity
  defp defines?(_head, _name, _arity), do: false

  defp runs_with_no_start?(body) do
    Enum.any?(Macro.prewalker(body), fn
      {{:., _, [{:__aliases__, _, [:Mix, :Task]}, run]}, _, [_task, args]}
      when run in [:run, :rerun] ->
        Enum.member?(Macro.prewalker(args), "--no-start")

      _node ->
        false
    end)
  end

  @doc """
  Each line of the product's prose that names `lagrange.exs`: a Markdown,
  YAML or text file, or a comment in a source file. These do not block and
  are never rewritten; whoever reads them rewords them.

  `root` is the product's directory, or its files as `{path, content}` pairs
  for a product that is not on disk, such as an Igniter test project.
  """
  @spec prose_findings(Path.t() | Enumerable.t({Path.t(), String.t()})) :: [finding()]
  def prose_findings(root) when is_binary(root) do
    root
    |> sources(prose_extensions())
    |> Stream.map(&{&1, File.read!(Path.join(root, &1))})
    |> prose_findings()
  end

  def prose_findings(files) do
    for {path, content} <- files,
        not String.starts_with?(path, "openspec/changes/"),
        Path.basename(path) != "CHANGELOG.md",
        {text, line} <- content |> String.split("\n") |> Enum.with_index(1),
        prose_mention?(path, text),
        do: {path, line, "mentions lagrange.exs in prose; reword it by hand"}
  end

  @doc false
  @spec prose_extensions() :: [String.t()]
  def prose_extensions, do: @prose ++ @code

  defp prose_mention?(path, text) do
    if Path.extname(path) in @code,
      do: text =~ ~r/(?:^|\s)#(?!\{).*lagrange\.exs/,
      else: String.contains?(text, "lagrange.exs")
  end

  @doc false
  @spec sources(Path.t(), [String.t()]) :: [Path.t()]
  def sources(root, extensions \\ @code) do
    glob = "**/*.{" <> Enum.map_join(extensions, ",", &String.trim_leading(&1, ".")) <> "}"

    root
    |> File.ls!()
    |> Enum.reject(&(&1 in @skipped or hidden_dir?(root, &1)))
    |> Enum.flat_map(fn entry ->
      if File.dir?(Path.join(root, entry)),
        do: Path.wildcard(Path.join([root, entry, glob])),
        else: [Path.join(root, entry)]
    end)
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.filter(&(Path.extname(&1) in extensions))
    |> Enum.reject(fn path -> Enum.any?(Path.split(path), &(&1 in @skipped)) end)
    |> Enum.sort()
  end

  defp hidden_dir?(root, entry),
    do: String.starts_with?(entry, ".") and File.dir?(Path.join(root, entry))

  @doc false
  # Whether `sources/2` lists the project-relative `path`, decided from the path
  # alone, for a project that is not on disk: no skipped directory, no hidden
  # name below the top level and no hidden top-level directory.
  @spec scanned?(Path.t(), [String.t()]) :: boolean()
  def scanned?(path, extensions \\ @code) do
    segments = Path.split(path)

    Path.extname(path) in extensions and not Enum.any?(segments, &(&1 in @skipped)) and
      (length(segments) == 1 or not Enum.any?(segments, &String.starts_with?(&1, ".")))
  end

  @doc false
  @spec file_findings(Path.t(), String.t()) :: [finding()]
  def file_findings(path, source) do
    checkout_uses(path, source) ++ imports(path, source) ++ migrations(path, source)
  end

  defp checkout(root) do
    if File.exists?(Path.join(root, "lagrange.exs")),
      do: [{"lagrange.exs", 1, "names the checkout; resolve it in mix.exs's lagrange/1"}],
      else: []
  end

  defp checkout_uses(path, source) do
    with true <- String.contains?(source, "lagrange.exs"),
         {:ok, ast} <- parse(source) do
      {_ast, found} =
        Macro.prewalk(ast, [], fn node, acc ->
          cond do
            evaluation(node) != :error ->
              {nil, [{path, line(node), "evaluates lagrange.exs"} | acc]}

            names_checkout_here?(node) ->
              {node, [{path, line(node), "names lagrange.exs, which the upgrade removes"} | acc]}

            true ->
              {node, acc}
          end
        end)

      found |> Enum.reverse() |> Enum.uniq()
    else
      _none -> []
    end
  end

  @doc false
  @spec parse(String.t()) :: {:ok, Macro.t()} | {:error, term()}
  def parse(source) do
    Code.string_to_quoted(source,
      columns: true,
      token_metadata: true,
      literal_encoder: &{:ok, {:__block__, &2, [&1]}}
    )
  end

  @doc false
  @spec evaluation(Macro.t()) :: {:ok, Macro.t(), Macro.t() | nil} | :error
  def evaluation({:elem, _, [call, index]}),
    do: if(zero?(index), do: eval_file(call), else: :error)

  def evaluation({:|>, _, [call, {:elem, _, [index]}]}),
    do: if(zero?(index), do: eval_file(call), else: :error)

  def evaluation(_node), do: :error

  defp zero?({:__block__, _, [0]}), do: true
  defp zero?(index), do: index == 0

  defp eval_file({{:., _, [{:__aliases__, _, [:Code]}, :eval_file]}, _, [path | base]})
       when length(base) <= 1,
       do: named(path, List.first(base))

  defp eval_file({:|>, _, [path, {{:., _, [{:__aliases__, _, [:Code]}, :eval_file]}, _, base}]})
       when length(base) <= 1,
       do: named(path, List.first(base))

  defp eval_file(_call), do: :error

  defp named(path, base), do: if(names_checkout?(path), do: {:ok, path, base}, else: :error)

  defp names_checkout?(ast) do
    {_ast, found} =
      Macro.prewalk(ast, false, fn
        text, false when is_binary(text) -> {text, checkout_path?(text)}
        node, found -> {node, found}
      end)

    found
  end

  @doc false
  @spec checkout_path?(String.t()) :: boolean()
  def checkout_path?(text) do
    text
    |> String.split()
    |> Enum.any?(&(&1 == "lagrange.exs" or String.ends_with?(&1, "/lagrange.exs")))
  end

  defp names_checkout_here?({:__block__, _, [text]}) when is_binary(text),
    do: checkout_path?(text)

  defp names_checkout_here?({:<<>>, _, parts}),
    do: Enum.any?(parts, &(is_binary(&1) and checkout_path?(&1)))

  defp names_checkout_here?(_node), do: false

  defp line({_form, meta, _args}) when is_list(meta), do: meta[:line] || 1
  defp line(_node), do: 1

  defp migrations(path, source) do
    if Path.basename(path) == "test_helper.exs",
      do:
        for(
          {line, number} <- numbered(source),
          Regex.match?(@migrations, line),
          do:
            {path, number, "names a package's migrations; use LagrangeTestKit.migration_paths/0"}
        ),
      else: []
  end

  defp imports(path, source) do
    with true <- String.contains?(path, "config/"),
         {:ok, ast} <- Code.string_to_quoted(source) do
      {_ast, found} =
        Macro.prewalk(ast, [], fn
          {:import_config, meta, [file]} = node, acc ->
            if inside_config?(file),
              do: {node, acc},
              else: {node, [{path, meta[:line], "imports config from outside config/"} | acc]}

          node, acc ->
            {node, acc}
        end)

      Enum.reverse(found)
    else
      _no_config -> []
    end
  end

  defp inside_config?(file) when is_binary(file),
    do: String.starts_with?(Path.expand(file, "/config"), "/config/")

  defp inside_config?({:<<>>, _meta, parts}),
    do: Enum.all?(parts, &(is_binary(&1) or match?({:"::", _, _}, &1))) and not dot_dot?(parts)

  defp inside_config?(file), do: package_priv?(file)

  defp package_priv?(file) do
    {_ast, {deps?, literals}} =
      Macro.prewalk(file, {false, []}, fn
        {{:., _, [{:__aliases__, _, [:Mix, :Project]}, :deps_paths]}, _, _} = node, {_, acc} ->
          {node, {true, acc}}

        literal, {deps?, acc} when is_binary(literal) ->
          {literal, {deps?, [literal | acc]}}

        node, acc ->
          {node, acc}
      end)

    deps? and Enum.all?(literals, &String.starts_with?(&1, "priv/"))
  end

  defp dot_dot?(parts), do: Enum.any?(parts, &(is_binary(&1) and String.contains?(&1, "..")))

  defp numbered(source), do: source |> String.split("\n") |> Enum.with_index(1)
end
