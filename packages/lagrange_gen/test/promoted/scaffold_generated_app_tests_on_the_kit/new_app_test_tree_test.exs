defmodule Lagrange.Promoted.ScaffoldGeneratedAppTestsOnTheKit.NewAppTestTreeTest do
  @moduledoc """
  Promoted out of the archived change scaffold-generated-app-tests-on-the-kit.

  `testing/FR-057` S1 to S3: a new generated app's test tree starts on the kit.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @backend :backend
  @page :page

  defp files(kind, %{tmp_dir: tmp}) do
    dir = Path.join(tmp, Atom.to_string(kind))
    Mix.Tasks.LagrangeGen.New.run([dir, "--render", "live", "--app", "probe"])

    tree =
      for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
          File.regular?(path),
          into: %{},
          do: {Path.relative_to(path, dir), File.read!(path)}

    case kind do
      :page ->
        tree

      :backend ->
        LagrangeGen.Backend.wire(
          tree,
          LagrangeGen.Backend.edits("probe", "Probe.Repo", "Probe.Domain")
        )
    end
  end

  defp module_body!(source, path) do
    assert {:ok, {:defmodule, _, [_name, [do: body]]}} = Code.string_to_quoted(source),
           "#{path} is not one module"

    case body do
      {:__block__, _, forms} -> forms
      form -> [form]
    end
    |> Enum.reject(&match?({:@, _, [{:moduledoc, _, _}]}, &1))
  end

  describe "the helper" do
    @describetag scenario: "testing/FR-057/S1"

    test "starts the kit with the app's repo, loads no file, and test/support is compiled",
         context do
      for {html, repo} <- [{@backend, "Probe.Repo"}, {@page, nil}] do
        files = files(html, context)
        helper = files["test/test_helper.exs"]

        assert helper =~ "LagrangeTestKit.start(",
               "the helper does not call LagrangeTestKit.start/1"

        if repo,
          do:
            assert(
              helper =~ ~r/LagrangeTestKit\.start\([^)]*repos: \[#{repo}\]/s,
              "the helper does not start the kit with #{repo}"
            )

        refute helper =~ "Code.require_file", "the helper still holds Code.require_file"

        mix = files["mix.exs"]
        assert mix =~ "elixirc_paths: elixirc_paths(Mix.env())", "mix.exs sets no elixirc_paths"

        assert mix =~ ~r/defp elixirc_paths\(:test\), do: \[[^\]]*"test\/support"/,
               "test/support is not in elixirc_paths(:test)"
      end
    end
  end

  describe "the cases" do
    @describetag scenario: "testing/FR-057/S2"

    test "data_case.ex and conn_case.ex are each one use of the kit's case naming the repo or endpoint",
         context do
      files = files(@backend, context)

      for {path, kit, named} <- [
            {"test/support/data_case.ex", "LagrangeTestKit.DataCase", ["repo: Probe.Repo"]},
            {"test/support/conn_case.ex", "LagrangeTestKit.ConnCase",
             ["endpoint: ProbeWeb.Endpoint", "repo: Probe.Repo"]}
          ] do
        source = files[path] || flunk("#{path} is not in a new app")

        assert [{:use, _, [_case | _]} = form] = module_body!(source, path),
               "#{path} holds more than one use of the kit's case"

        line = Macro.to_string(form)
        assert line =~ kit, "#{path} does not use #{kit}: #{line}"
        for name <- named, do: assert(line =~ name, "#{path} does not name #{name}: #{line}")

        for logic <- ~w(Sandbox start_owner checkout on_exit setup) do
          refute source =~ logic, "#{path} holds #{logic}"
        end
      end
    end
  end

  describe "the readers and the dependency" do
    @describetag scenario: "testing/FR-057/S3"

    test "lagrange_test_kit is a test-only dependency, vendored, and the readers' switch is on",
         context do
      for html <- [@backend, @page] do
        files = files(html, context)

        assert files["mix.exs"] =~
                 ~s({:lagrange_test_kit, path: "vendor/lagrange_test_kit", only: :test}),
               "mix.exs does not take lagrange_test_kit only: :test"

        assert files["config/test.exs"] =~ ~r/^config :lagrange_app, test_kit: true$/m,
               "config/test.exs does not set config :lagrange_app, test_kit: true"

        assert Map.has_key?(files, "vendor/lagrange_test_kit/mix.exs"),
               "vendor/lagrange_test_kit is not in the app"

        assert Map.has_key?(files, "vendor/gatehouse/mix.exs"),
               "vendor/gatehouse, which mix.exs names, is not in the app"
      end
    end
  end
end
