defmodule Ops.TestPutEnv do
  @moduledoc """
  The `Application.put_env` and `put_all_env` calls in test files (`testing/FR-039`) and the
  `System.put_env/1,2` and `System.delete_env/1` calls in test files and test
  support (`testing/FR-049`), each named with its file, its line and the
  declaration that replaces it. A call on an application no project or
  dependency defines is a fake application's own environment and is not
  reported; neither is a file of a project that cannot read `Lagrange.Config`
  (a package that depends on neither `lagrange_resource` nor `lagrange_kernel`), nor an OS
  env write in one of `@os_env_sites`. Reads source.
  The calls are the `put_env` and `os_env` rows of `LagrangeGen.TestHygiene`.
  """

  @root Path.expand("../..", __DIR__)
  @tests [
    "packages/*/test/**/*_test.exs",
    "packages/*/test/support/**/*.ex"
  ]

  @os_env_sites [
    # Proves a confined server drops the credential the host's OS environment holds; no
    # declared variable stands in for the real one.
    "packages/lagrange_model_access/test/lagrange/model_access/cli/servers_host_test.exs",
    # Counts every git process of a tick by git's own trace variable; gatehouse starts some
    # of them, and it depends on no package that hands a declared variable to a child.
    "packages/lagrange_loop/test/lagrange/loop/watch_beside_test.exs"
  ]

  @ours [
    :lagrange_engine,
    :lagrange_kernel,
    :lagrange_billing,
    :lagrange_storage,
    :lagrange_platform,
    :lagrange_resource,
    :lagrange_model_access
  ]
  @writes for %{name: name, match: {:call, mfas}} <- LagrangeGen.TestHygiene.rules(),
              name in [:put_env, :os_env],
              mfa <- mfas,
              into: %{},
              do: {mfa, name}
  @runtime [:kernel, :stdlib, :elixir, :logger, :ex_unit, :mix, :iex, :eex, :crypto, :ssl, :inets]

  @type finding :: %{file: String.t(), line: pos_integer(), detail: String.t()}

  @doc """
  Each `Application.put_env` call in a test file of `files` on an application
  the code base knows, each OS env write outside `@os_env_sites`, and each
  `Mix.shell/1` call: all set the whole run's state.
  """
  @spec findings([Path.t()]) :: [finding()]
  def findings(files) do
    known = known_apps()

    for file <- files,
        text = File.read!(file),
        String.contains?(text, ["_env", "Mix.shell("]),
        {:ok, ast} <- [Code.string_to_quoted(text, file: file, columns: false)],
        attributes = attributes(ast),
        {line, call, args} <- calls(ast),
        reported?(call, file, args, attributes, known),
        do: %{file: file, line: line, detail: detail(call, args, attributes)}
  end

  @doc "The test files and test support under `root` whose project can read `Lagrange.Config`."
  @spec test_files(Path.t()) :: [Path.t()]
  def test_files(root \\ @root) do
    @tests
    |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
    |> Enum.uniq()
    |> Enum.filter(&reads_config?(&1, root))
    |> Enum.sort()
  end

  @doc "The report lines for `argv`'s files, or for every test file when it is empty."
  @spec main([String.t()]) :: [String.t()]
  def main(argv) do
    files =
      if argv == [],
        do: test_files(),
        else: argv |> Enum.map(&Path.expand(&1, @root)) |> Enum.filter(&reads_config?(&1, @root))

    for finding <- files |> Enum.filter(&File.exists?/1) |> findings(),
        do: "  #{Path.relative_to(finding.file, @root)}:#{finding.line} #{finding.detail}"
  end

  defp calls(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [:Mix]}, :shell]}, meta, [_shell] = args} = node, acc ->
          {node, [{meta[:line], :shell, args} | acc]}

        {{:., _, [{:__aliases__, _, parts}, fun]}, meta, args} = node, acc
        when is_atom(fun) and is_list(args) ->
          case Map.get(@writes, {Enum.all?(parts, &is_atom/1) && Module.concat(parts), fun}) do
            :put_env -> {node, [{meta[:line], {:application, fun}, args} | acc]}
            :os_env -> {node, [{meta[:line], {:system, fun}, args} | acc]}
            nil -> {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp reported?({:application, :delete_env}, _file, _args, _attributes, _known), do: false

  defp reported?({:application, :put_all_env}, file, [config | _], _attributes, known) do
    String.ends_with?(file, "_test.exs") and
      not (Keyword.keyword?(config) and Enum.all?(Keyword.keys(config), &(&1 not in known)))
  end

  defp reported?({:application, _fun}, file, args, attributes, known) do
    app = app(args, attributes)
    String.ends_with?(file, "_test.exs") and (app == nil or app in known)
  end

  defp reported?(:shell, _file, _args, _attributes, _known), do: true

  defp reported?({:system, _fun}, file, _args, _attributes, _known),
    do: Path.relative_to(file, @root) not in @os_env_sites

  defp reads_config?(file, root) do
    case file |> Path.relative_to(root) |> Path.split() do
      ["packages", "lagrange_resource" | _] ->
        true

      ["packages", project | _] ->
        mix = Path.join([root, "packages", project, "mix.exs"])
        File.exists?(mix) and File.read!(mix) =~ ~r/:lagrange_(resource|platform)[^a-z_]/

      _ ->
        false
    end
  end

  defp known_apps do
    projects =
      ["deps/*", "packages/*"]
      |> Enum.flat_map(&Path.wildcard(Path.join(@root, &1)))
      |> Enum.map(&String.to_atom(Path.basename(&1)))

    MapSet.new(@runtime ++ @ours ++ projects)
  end

  defp attributes(ast) do
    {_ast, found} =
      Macro.prewalk(ast, %{}, fn
        {:@, _, [{name, _, [value]}]} = node, acc when is_atom(name) and is_atom(value) ->
          {node, Map.put(acc, name, value)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp app([app | _], _attributes) when is_atom(app), do: app
  defp app([{:@, _, [{name, _, _}]} | _], attributes), do: Map.get(attributes, name)
  defp app(_args, _attributes), do: nil

  defp detail(:shell, _args, _attributes),
    do:
      "calls Mix.shell/1, which every async test shares; " <>
        "call LagrangeTestKit.Shell.capture/0 for this test's messages"

  defp detail({:system, fun}, _args, _attributes) do
    "calls System.#{fun}; declare the variable with with_env/1 or an `env:` tag " <>
      "(read through Lagrange.Env), and pass it to a child process as `env:`"
  end

  defp detail({:application, :put_all_env}, _args, _attributes) do
    "calls Application.put_all_env; in a serial test declare each key as a `global_config:` " <>
      "tag, or LagrangeTestKit.State.global_config/2 for a value built in the test"
  end

  defp detail({:application, _fun}, args, attributes), do: detail(app(args, attributes), args)

  defp detail(app, [_app, key | _]) when app in @ours and is_atom(key) do
    "calls Application.put_env; declare it as `@tag config: [#{app}: [#{key}: ...]]` " <>
      "(read through Lagrange.Config), or with_config/2 for a value built in the test"
  end

  defp detail(app, _args) when app in @ours do
    "calls Application.put_env; declare it as a `config:` tag " <>
      "(read through Lagrange.Config), or with_config/2 for a value built in the test"
  end

  defp detail(_app, _args) do
    "calls Application.put_env; in a serial test declare it as a `global_config:` tag, " <>
      "or LagrangeTestKit.State.global_config/2 for a value built in the test"
  end
end
