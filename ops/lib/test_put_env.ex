defmodule Ops.TestPutEnv do
  @moduledoc """
  The `Application.put_env` calls in test files (`testing/FR-039`), each
  named with its file, its line and the tag that replaces it. A call on an
  application no project or dependency defines is a fake application's own
  environment and is not reported; neither is a test file of a project that
  cannot read `Axonn.Config` (`sdk/*`, and packages that do not depend on
  `axonn_resource`). Reads source. Not compiled into any application: `Ops.Gates` and the
  graders load it with `Code.require_file/2`.
  """

  @root Path.expand("../..", __DIR__)
  @tests [
    "apps/*/test/**/*_test.exs",
    "packages/*/test/**/*_test.exs",
    "sdk/*/test/**/*_test.exs"
  ]

  @ours [
    :axonn,
    :axonn_web,
    :axonn_admin,
    :axonn_engine,
    :axonn_platform,
    :axonn_resource,
    :axonn_model_access
  ]
  @runtime [:kernel, :stdlib, :elixir, :logger, :ex_unit, :mix, :iex, :eex, :crypto, :ssl, :inets]

  @type finding :: %{file: String.t(), line: pos_integer(), detail: String.t()}

  @doc """
  Each `Application.put_env` call in `files` on an application the code base
  knows, and each `Mix.shell/1` call: both set the whole run's state.
  """
  @spec findings([Path.t()]) :: [finding()]
  def findings(files) do
    known = known_apps()

    for file <- files,
        text = File.read!(file),
        String.contains?(text, ["put_env", "Mix.shell("]),
        {:ok, ast} <- [Code.string_to_quoted(text, file: file, columns: false)],
        attributes = attributes(ast),
        finding <- put_envs(file, ast, attributes, known) ++ shells(file, ast),
        do: finding
  end

  defp put_envs(file, ast, attributes, known) do
    for {line, args} <- calls(ast),
        app = app(args, attributes),
        app == nil or app in known,
        do: %{file: file, line: line, detail: detail(app, args)}
  end

  defp shells(file, ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [:Mix]}, :shell]}, meta, [_shell]} = node, acc ->
          detail =
            "calls Mix.shell/1, which every async test shares; " <>
              "call Axonn.TestKit.Shell.capture/0 for this test's messages"

          {node, [%{file: file, line: meta[:line], detail: detail} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  @doc "The `*_test.exs` files under `root` whose project can read `Axonn.Config`."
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
        {{:., _, [{:__aliases__, _, [:Application]}, :put_env]}, meta, args} = node, acc ->
          {node, [{meta[:line], args} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp reads_config?(file, root) do
    case file |> Path.relative_to(root) |> Path.split() do
      ["apps" | _] ->
        true

      ["packages", "axonn_resource" | _] ->
        true

      ["packages", project | _] ->
        mix = Path.join([root, "packages", project, "mix.exs"])
        File.exists?(mix) and File.read!(mix) =~ ~r/:axonn_(resource|platform)[^a-z_]/

      _ ->
        false
    end
  end

  defp known_apps do
    projects =
      ["deps/*", "apps/*", "packages/*", "sdk/*"]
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

  defp detail(app, [_app, key | _]) when app in @ours and is_atom(key) do
    "calls Application.put_env; declare it as `@tag config: [#{app}: [#{key}: ...]]` " <>
      "(read through Axonn.Config), or with_config/2 for a value built in the test"
  end

  defp detail(app, _args) when app in @ours do
    "calls Application.put_env; declare it as a `config:` tag " <>
      "(read through Axonn.Config), or with_config/2 for a value built in the test"
  end

  defp detail(_app, _args) do
    "calls Application.put_env; in a serial test declare it as a `global_config:` tag, " <>
      "or Axonn.TestKit.State.global_config/2 for a value built in the test"
  end
end
