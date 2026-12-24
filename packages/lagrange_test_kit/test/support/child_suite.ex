defmodule KitTest.ChildSuite do
  @moduledoc """
  A fixture app's suite run in a child VM over this package's build, as `mix test` runs a
  product's: its `config/config.exs`, the files of `lib` and `test/support`, `test/test_helper.exs`
  and then the test files, with the command line's `--max-cases` configured before the helper, as Mix does. The kit and its dependencies come from the build's `lib` directory through
  `ERL_LIBS`, so the child compiles nothing but the fixture.
  """

  @runner ~S"""
  {:ok, _} = Application.ensure_all_started([:mix, :telemetry, :ecto])
  for app <- String.split(System.get_env("CHILD_START", ""), " ", trim: true), do: {:ok, _} = Application.ensure_all_started(String.to_atom(app))

  for {app, config} <- Config.Reader.read!("config/config.exs", env: :test, target: :host),
      do: Application.put_all_env([{app, config}], persistent: true)

  Code.put_compiler_option(:ignore_module_conflict, true)
  for file <- Enum.flat_map(["lib/**/*.ex", "test/support/**/*.ex"], &Path.wildcard/1), do: Code.compile_file(file)

  {options, _rest, _other} = OptionParser.parse(System.argv(), strict: [max_cases: :integer])
  {:ok, _} = Application.ensure_all_started(:ex_unit)
  if cases = options[:max_cases], do: ExUnit.configure(max_cases: cases)
  ExUnit.configure(autorun: false)
  Code.require_file("test/test_helper.exs")
  for file <- Path.wildcard("test/**/*_test.exs"), do: Code.require_file(file)
  result = ExUnit.run()
  exit({:shutdown, if(result.failures > 0, do: 2, else: 0)})
  """

  @doc """
  Writes the fixture into `dir` and runs its suite there. `files` maps a path under `dir` to its
  text; `config` is the text of `config/test.exs`. Options: `args:` (the arguments of the run, as `System.argv/0` gives them; only
  `--max-cases N` is applied) and `env:` (further `{name, value}` pairs), `libs:` (further `ERL_LIBS` directories, after the kit's) and `start:` (applications started before the config is read). Returns
  `{output, exit_status}`.
  """
  @spec run(Path.t(), %{Path.t() => String.t()}, String.t(), keyword()) ::
          {String.t(), non_neg_integer()}
  def run(dir, files, config, opts \\ []) do
    write(dir, "config/config.exs", "import Config\nimport_config \"test.exs\"\n")
    write(dir, "config/test.exs", "import Config\n" <> config)
    for {path, text} <- files, do: write(dir, path, text)

    System.cmd("elixir", ["-e", @runner, "--" | Keyword.get(opts, :args, [])],
      cd: dir,
      env:
        Gatehouse.Tests.ChildEnv.env(
          [
            {"ERL_LIBS",
             Enum.join(
               [Path.join(Mix.Project.build_path(), "lib") | Keyword.get(opts, :libs, [])],
               ":"
             )},
            {"CHILD_START", opts |> Keyword.get(:start, []) |> Enum.join(" ")},
            # A fixture is its own product: a parent run under LAGRANGE_GATE=precommit would make
            # the child deselect the fixture's resources, which no diff touches, so the child runs
            # the full gate whatever its parent's.
            {"LAGRANGE_GATE", "prepush"}
          ] ++ Keyword.get(opts, :env, [])
        ),
      stderr_to_stdout: true
    )
  end

  defp write(dir, path, text) do
    full = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, text)
  end

  @doc "The values of the `probe name=value` lines a child test printed, by name."
  @spec probes(String.t()) :: %{String.t() => String.t()}
  def probes(output) do
    for "probe " <> rest <- String.split(output, "\n"),
        [name, value] = String.split(String.trim_trailing(rest), "=", parts: 2),
        into: %{},
        do: {name, value}
  end
end
