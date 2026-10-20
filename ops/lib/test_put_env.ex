if !Code.ensure_loaded?(AxonnGen.TestHygiene),
  do: Code.require_file("../../sdk/axonn_gen/lib/axonn_gen/test_hygiene.ex", __DIR__)

defmodule Ops.TestPutEnv do
  @moduledoc """
  The `Application.put_env` calls in test files (`testing/FR-039`) and the
  `System.put_env/1,2` and `System.delete_env/1` calls in test files and test
  support (`testing/FR-049`), each named with its file, its line and the
  declaration that replaces it. A call on an application no project or
  dependency defines is a fake application's own environment and is not
  reported; neither is a file of a project that cannot read `Axonn.Config`
  (`sdk/*`, and packages that do not depend on `axonn_resource`), nor an OS
  env write in one of `@os_env_sites`. Reads source. Not compiled into any
  application: `Ops.Gates` and the graders load it with `Code.require_file/2`.
  The calls are the `put_env` and `os_env` rows of `AxonnGen.TestHygiene`.
  """

  @root Path.expand("../..", __DIR__)
  @tests [
    "apps/*/test/**/*_test.exs",
    "packages/*/test/**/*_test.exs",
    "sdk/*/test/**/*_test.exs",
    "apps/*/test/support/**/*.ex",
    "packages/*/test/support/**/*.ex"
  ]

  @os_env_sites [
    "apps/axonn/test/axonn/accounts/identity_base_url_config_test.exs",
    "apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs",
    "apps/axonn/test/axonn/design/reference/discovery_config_test.exs",
    "apps/axonn/test/axonn/design/reference/images_config_test.exs",
    "apps/axonn/test/axonn/design/refero/credential_test.exs",
    "apps/axonn/test/axonn/engine/roles/model/delegated_cli_unconfinable_host_test.exs",
    "apps/axonn/test/axonn/hosting/ai_token_config_test.exs",
    "apps/axonn/test/axonn/hosting/beam_bundlers_config_test.exs",
    "apps/axonn/test/axonn/mailer/unisender_go/credential_test.exs",
    "apps/axonn/test/axonn/routing/origin_config_test.exs",
    "apps/axonn/test/axonn/routing/reconcile_schedule_test.exs",
    "apps/axonn/test/axonn/tracing_wired_test.exs",
    "apps/axonn/test/promoted/prewarm_a_beam_sandbox_from_the_host/beam_prewarm_config_test.exs"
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
  @writes (for %{name: name, match: {:call, mfas}} <- AxonnGen.TestHygiene.rules(),
                name in [:put_env, :os_env],
                mfa <- mfas,
                into: %{},
                do: {mfa, name})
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

  @doc "The test files and test support under `root` whose project can read `Axonn.Config`."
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

  defp reported?({:application, _fun}, file, args, attributes, known) do
    app = app(args, attributes)
    String.ends_with?(file, "_test.exs") and (app == nil or app in known)
  end

  defp reported?(:shell, _file, _args, _attributes, _known), do: true

  defp reported?({:system, _fun}, file, _args, _attributes, _known),
    do: Path.relative_to(file, @root) not in @os_env_sites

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

  defp detail(:shell, _args, _attributes),
    do:
      "calls Mix.shell/1, which every async test shares; " <>
        "call AxonnTestKit.Shell.capture/0 for this test's messages"

  defp detail({:system, fun}, _args, _attributes) do
    "calls System.#{fun}; declare the variable with with_env/1 or an `env:` tag " <>
      "(read through Axonn.Env), and pass it to a child process as `env:`"
  end

  defp detail({:application, _fun}, args, attributes), do: detail(app(args, attributes), args)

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
      "or AxonnTestKit.State.global_config/2 for a value built in the test"
  end
end
