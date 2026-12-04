defmodule Lagrange.Promoted.PublishTheTestKitAsOneSurface.KitReadersTest do
  @moduledoc """
  Promoted out of the archived change publish-the-test-kit-as-one-surface.

  `testing/FR-056/S4` -- no overlay in production.
  `testing/FR-056/S5` -- the builder's callers moved with no copy left.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "compiles the readers under :prod"

  @root Path.expand("../../../../..", __DIR__)
  @kit Path.join(@root, "packages/lagrange_test_kit")

  @readers [
    {"packages/lagrange_app/lib/lagrange_app/config.ex", LagrangeApp.Config,
     [{Application, :get_env, 3}]},
    {"packages/lagrange_app/lib/lagrange_app/env.ex", LagrangeApp.Env, [{System, :get_env, 2}]},
    {"packages/lagrange_app/lib/lagrange_app/clock.ex", LagrangeApp.Clock,
     [{DateTime, :utc_now, 0}]},
    {"packages/lagrange_app/lib/lagrange_app/port.ex", LagrangeApp.Port, []}
  ]

  @builder [
    {"packages/lagrange_resource/lib/lagrange/config.ex", Lagrange.Config},
    {"packages/lagrange_resource/lib/lagrange/env.ex", Lagrange.Env},
    {"packages/lagrange_resource/lib/lagrange/resource/binding.ex", Lagrange.Resource.Binding},
    {"packages/lagrange_engine/lib/lagrange/engine/clock.ex", Lagrange.Engine.Clock},
    {"packages/lagrange_resource/lib/lagrange/owner.ex", Lagrange.Owner}
  ]

  @compile_prod ~S"""
  Mix.start()
  Mix.env(:prod)

  defmodule CompileProd.MixProject do
    use Mix.Project
    def project, do: [app: :compile_prod, version: "0.0.0"]
  end

  [out | files] = System.argv()
  {:ok, _modules, _diagnostics} =
    Kernel.ParallelCompiler.compile_to_path(files, out, return_diagnostics: true)
  """

  defp atoms(out, module) do
    beam = Path.join(out, "#{module}.beam") |> String.to_charlist()

    {:ok, {_module, [atoms: atoms, imports: imports]}} =
      :beam_lib.chunks(beam, [:atoms, :imports])

    {Enum.map(atoms, &elem(&1, 1)), imports}
  end

  defp kit_atom?(atom), do: String.starts_with?(Atom.to_string(atom), "Elixir.LagrangeTestKit")

  describe "no overlay in production" do
    @describetag scenario: "testing/FR-056/S4"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "a :prod compile of every reader holds no kit and only the plain call", %{tmp_dir: tmp} do
      files = Enum.map(@readers, &elem(&1, 0)) ++ Enum.map(@builder, &elem(&1, 0))

      for file <- files,
          do: assert(File.regular?(Path.join(@root, file)), "#{file} does not exist")

      script = Path.join(tmp, "compile_prod.exs")
      File.write!(script, @compile_prod)
      out = Path.join(tmp, "ebin")
      File.mkdir_p!(out)

      {output, status} =
        System.cmd(
          System.find_executable("elixir"),
          ["-pa", Path.dirname(:code.which(Boundary)), script, out] ++
            Enum.map(files, &Path.join(@root, &1)),
          cd: tmp,
          stderr_to_stdout: true,
          env: Gatehouse.Tests.ChildEnv.env([{"MIX_ENV", "prod"}])
        )

      assert status == 0, output

      for {_file, module, plain} <- @readers do
        {atoms, imports} = atoms(out, module)
        assert Enum.filter(atoms, &kit_atom?/1) == [], "#{inspect(module)} names the kit"
        refute :"$callers" in atoms, "#{inspect(module)} walks $callers"

        calls =
          imports
          |> Enum.reject(fn {mod, _f, _a} -> mod in [:erlang, module] end)
          |> MapSet.new()

        assert calls == MapSet.new(plain),
               "#{inspect(module)} calls #{inspect(MapSet.to_list(calls))}, not #{inspect(plain)}"
      end

      for {_file, module} <- @builder do
        {atoms, _imports} = atoms(out, module)
        assert Enum.filter(atoms, &kit_atom?/1) == [], "#{inspect(module)} names the kit"
      end
    end
  end

  describe "the builder's callers moved with no copy left" do
    @describetag scenario: "testing/FR-056/S5"

    defp defined(glob) do
      for file <- Path.wildcard(Path.join(@root, glob)),
          [_, name] <- Regex.scan(~r/^\s*defmodule\s+([A-Z][\w.]*)/m, File.read!(file)),
          do: {name, Path.relative_to(file, @root)}
    end

    test "no module the kit defines is defined in test support or a package" do
      kit =
        defined("packages/lagrange_test_kit/lib/**/*.ex")
        |> Enum.map(&elem(&1, 0))
        |> MapSet.new()

      for wanted <-
            ~w(LagrangeTestKit LagrangeTestKit.DataCase LagrangeTestKit.ConnCase LagrangeTestKit.Config
               LagrangeTestKit.Env LagrangeTestKit.Shares LagrangeTestKit.Owner LagrangeTestKit.Events
               LagrangeTestKit.State LagrangeTestKit.Clock LagrangeTestKit.Ports LagrangeTestKit.Seed),
          do: assert(wanted in kit, "the kit does not define #{wanted}")

      copies =
        for glob <- [
              "packages/*/test/support/**/*.ex",
              "packages/*/lib/**/*.ex"
            ],
            {name, file} <- defined(glob),
            not String.starts_with?(file, "packages/lagrange_test_kit/"),
            name in kit,
            do: "#{name} in #{file}"

      assert copies == []
    end

    @tag subject: "testing/FR-056/S5/builder-s-data-case-config-compile"
    test "the builder's data case and with_config compile against the kit" do
      for module <- [LagrangeTestKit.Config, LagrangeTestKit.DataCase, LagrangeTestKit.Env] do
        assert Code.ensure_loaded?(module), "#{inspect(module)} is not loaded"
        source = module.module_info(:compile)[:source] |> to_string()
        assert String.starts_with?(source, @kit), "#{inspect(module)} is compiled from #{source}"
      end
    end
  end
end

defmodule Lagrange.Promoted.PublishTheTestKitAsOneSurface.KitStandaloneTest do
  @moduledoc """
  Promoted out of the archived change publish-the-test-kit-as-one-surface.

  `testing/FR-055/S4` -- the examples run alone and async.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "runs the kit's own suite from its directory"

  @root Path.expand("../../../../..", __DIR__)
  @kit Path.join(@root, "packages/lagrange_test_kit")

  @moduletag timeout: :infinity

  defp database_url(suffix) do
    if url = System.get_env("DATABASE_URL") do
      uri = URI.parse(url)
      URI.to_string(%{uri | path: "/acme_kit_#{suffix}#{System.get_env("MIX_TEST_PARTITION")}"})
    end
  end

  defp example_fixtures, do: Path.wildcard(Path.join(@kit, "test/examples/**/*_test.exs"))

  describe "the examples run alone and async" do
    @describetag scenario: "testing/FR-055/S4"

    test "every example module is async: true and names no product module" do
      assert example_fixtures() != [],
             "no examples under packages/lagrange_test_kit/test/examples"

      for file <- example_fixtures() do
        source = File.read!(file)
        rel = Path.relative_to(file, @root)

        for [use_line] <- Regex.scan(~r/^\s*use [A-Z][\w.]*(?:,[^\n]*)?$/m, source),
            use_line =~ ~r/Case\b/,
            do: assert(use_line =~ ~r/async: true/, "#{rel}: #{String.trim(use_line)}")

        assert source =~ ~r/async: true/, "#{rel} is not async: true"
        refute source =~ ~r/async: false/, "#{rel} is async: false"
        refute source =~ ~r/\bAxonn\.(?!TestKit\b)[A-Z]/, "#{rel} names a product module"
      end
    end

    @tag subject: "testing/FR-055/S4/package-s-suite-passes-from-own"
    test "the package's suite passes from its own directory, with nothing from other packages" do
      assert File.regular?(Path.join(@kit, "mix.exs")),
             "packages/lagrange_test_kit/mix.exs does not exist"

      mix = File.read!(Path.join(@kit, "mix.exs"))

      for name <- File.ls!(Path.join(@root, "packages")),
          name != "gatehouse",
          do: refute(mix =~ ~r/\{:#{name}\b/, "the kit depends on #{name}")

      refute mix =~ ~r/path: "[^"]*packages\//

      Enum.each(Path.wildcard(Path.join(@kit, "_build/test/lib/lagrange*")), &File.rm_rf!/1)

      {output, status} =
        System.cmd("mix", ["test", "--color"],
          cd: @kit,
          stderr_to_stdout: true,
          env:
            Gatehouse.Tests.ChildEnv.env([
              {"MIX_ENV", "test"},
              {"MIX_DEPS_PATH", Path.join(@root, "deps")},
              {"MIX_BUILD_PATH", nil},
              {"MIX_BUILD_ROOT", nil},
              {"DATABASE_URL", database_url("test_kit")}
            ])
        )

      assert status == 0, output
      assert output =~ ~r/\d+ tests?, 0 failures|Result: [1-9]\d* passed\b/, output

      gatehouse_own =
        ~r/\{:(lagrange_\w+), path:/
        |> Regex.scan(File.read!(Path.join(@root, "packages/gatehouse/mix.exs")),
          capture: :all_but_first
        )
        |> List.flatten()

      built = File.ls!(Path.join(@kit, "_build/test/lib"))

      assert Enum.filter(built, &String.starts_with?(&1, "lagrange")) -- gatehouse_own ==
               ["lagrange_test_kit"]
    end
  end
end

defmodule Lagrange.Promoted.PublishTheTestKitAsOneSurface.PortFakeTest do
  @moduledoc """
  Promoted out of the archived change publish-the-test-kit-as-one-surface.

  `testing/FR-056/S2` -- an expectation is verified at exit.
  `testing/FR-056/S3` -- a fake that breaks the behaviour is refused when bound.
  """
  use ExUnit.Case, async: true

  defmodule Mailer do
    @callback deliver(term()) :: :ok
  end

  defmodule Notifier do
    @callback notify(term()) :: :ok
    @callback notify_later(term()) :: :ok
  end

  defmodule Smtp do
    def deliver(_message), do: :sent
  end

  defmodule Partial do
    def notify(_message), do: :ok
  end

  defmodule Whole do
    def notify(_message), do: :whole
    def notify_later(_message), do: :whole
  end

  @ports LagrangeTestKit.Ports
  @config LagrangeTestKit.Config
  @reader LagrangeApp.Port

  defp kit!(module, function, args) do
    if Code.ensure_loaded?(module) and function_exported?(module, function, length(args)),
      do: apply(module, function, args),
      else: flunk("#{inspect(module)}.#{function}/#{length(args)} is not defined")
  end

  defp registered do
    kit!(@config, :with_config, [
      :lagrange_test_kit,
      [ports: [mailer: Mailer, notifier: Notifier]]
    ])
  end

  describe "an expectation is verified at exit" do
    @describetag scenario: "testing/FR-056/S2"

    test "one call against an expected two fails naming the port and both counts" do
      registered()
      kit!(@ports, :expect_port, [:mailer, fn _message -> :faked end, 2])

      task =
        Task.async(fn -> kit!(@reader, :impl, [:mailer, Smtp]).deliver(:welcome) end)

      assert Task.await(task) == :faked

      error = assert_raise ExUnit.AssertionError, fn -> kit!(@ports, :verify!, [self()]) end
      message = Exception.message(error)
      assert message =~ ":mailer"
      assert message =~ "expected 2"
      assert message =~ "got 1"
    end

    @tag subject: "testing/FR-056/S2/expected-count-passes"
    test "the expected count passes" do
      registered()
      kit!(@ports, :expect_port, [:mailer, fn _message -> :faked end, 1])
      assert kit!(@reader, :impl, [:mailer, Smtp]).deliver(:welcome) == :faked
      assert kit!(@ports, :verify!, [self()]) == :ok
    end
  end

  describe "a fake that breaks the behaviour is refused when bound" do
    @describetag scenario: "testing/FR-056/S3"

    test "stub_port names the missing callback" do
      registered()

      assert_raise ArgumentError, ~r/notify_later\/1/, fn ->
        kit!(@ports, :stub_port, [:notifier, Partial])
      end

      assert kit!(@ports, :stub_port, [:notifier, Whole]) == :ok
      assert kit!(@reader, :impl, [:notifier, Partial]) == Whole
    end
  end
end

defmodule Lagrange.Promoted.PublishTheTestKitAsOneSurface.SecondProductTest do
  @moduledoc """
  Promoted out of the archived change publish-the-test-kit-as-one-surface.

  `testing/FR-056/S1` -- a second product uses every entry async.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "runs the fixture product's suite twice"

  @root Path.expand("../../../../..", __DIR__)
  @fixtures Path.expand("../../../test_fixtures/second_product", __DIR__)

  @moduletag timeout: :infinity

  @uses [
    {"DataCase", ~r/use LagrangeTestKit\.DataCase\b/},
    {"ConnCase", ~r/use LagrangeTestKit\.ConnCase\b/},
    {"with_config/2", ~r/\bwith_config\(/},
    {"with_env/1", ~r/\bwith_env\(/},
    {"freeze/1", ~r/\bfreeze\(/},
    {"advance/1", ~r/\badvance\(/},
    {"assert_event/2", ~r/\bassert_event\(/},
    {"refute_event/2", ~r/\brefute_event\(/},
    {"stub_port/2", ~r/\bstub_port\(/},
    {"expect_port/3", ~r/\bexpect_port\(/},
    {"seed!/3", ~r/\bseed!\(/},
    {"quarantine", ~r/@tag :quarantine\b/},
    {"start/1", ~r/LagrangeTestKit\.start\(/}
  ]

  @node_writes ~r/Application\.(put_env|delete_env|put_all_env)|System\.(put_env|delete_env)|:persistent_term\.put|Process\.sleep/

  defp database_url do
    if url = System.get_env("DATABASE_URL") do
      uri = URI.parse(url)
      URI.to_string(%{uri | path: "/second_product#{System.get_env("MIX_TEST_PARTITION")}"})
    else
      case LagrangeTestKit.Database.open(System.get_env(), "second_product") do
        {:named, url} ->
          url

        {:run, run} ->
          on_exit(fn -> LagrangeTestKit.Database.close(run) end)
          run.url
      end
    end
  end

  defp run do
    System.cmd("mix", ["test"],
      cd: @fixtures,
      stderr_to_stdout: true,
      env:
        Gatehouse.Tests.ChildEnv.env([
          {"MIX_ENV", "test"},
          {"MIX_DEPS_PATH", Path.join(@root, "deps")},
          {"MIX_BUILD_PATH", nil},
          {"MIX_BUILD_ROOT", nil},
          {"DATABASE_URL", database_url()}
        ])
    )
  end

  describe "a second product uses every entry async" do
    @describetag scenario: "testing/FR-056/S1"

    test "the product depends on the kit and lagrange_app only, and its tests write nothing of the node's" do
      mix = File.read!(Path.join(@fixtures, "mix.exs"))
      assert mix =~ ~r/\{:lagrange_test_kit,/
      assert mix =~ ~r/\{:lagrange_app,/

      for name <- File.ls!(Path.join(@root, "packages")),
          name not in ~w(lagrange_app lagrange_test_kit),
          do: refute(mix =~ ~r/\{:#{name}\b/, "the product depends on #{name}")

      tests = Path.wildcard(Path.join(@fixtures, "test/**/*_test.exs"))
      support = Path.wildcard(Path.join(@fixtures, "test/support/**/*.ex"))
      helper = File.read!(Path.join(@fixtures, "test/test_helper.exs"))
      assert tests != []

      for file <- tests do
        source = File.read!(file)
        assert source =~ ~r/async: true/, "#{Path.basename(file)} is not async: true"
        refute source =~ ~r/async: false/, Path.basename(file)
      end

      for file <- tests ++ support,
          do: refute(File.read!(file) =~ @node_writes, "#{Path.basename(file)} writes the node")

      all = Enum.map_join(tests ++ support, "\n", &File.read!/1) <> helper

      for {entry, pattern} <- @uses,
          do: assert(all =~ pattern, "the product's suite does not use #{entry}")
    end

    @tag subject: "testing/FR-056/S1/suite-passes-twice-row"
    test "its suite passes twice in a row" do
      for round <- 1..2 do
        {output, status} = run()
        assert status == 0, "run #{round}:\n#{output}"

        assert output =~ ~r/\d+ tests?, 0 failures|Result: [1-9]\d* passed\b/,
               "run #{round}:\n#{output}"
      end
    end
  end
end
