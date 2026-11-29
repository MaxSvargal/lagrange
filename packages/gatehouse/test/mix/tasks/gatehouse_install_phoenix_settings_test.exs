# protects: the installer leaves a new Phoenix project gated, and with gatehouse_openspec enables the Claude plugin and its hooks while keeping the settings already there (verification/FR-081/S1 to S2, testing/FR-1137/S1)
Code.require_file("../../support/install_fixture.exs", __DIR__)

defmodule Mix.Tasks.Gatehouse.InstallPhoenixSettingsTest do
  # Sync: node_global -- Igniter's test projects run tasks in this node.
  use ExUnit.Case, async: false
  # guards: Mix.Tasks.Gatehouse.Install

  import Igniter.Test
  import Gatehouse.InstallFixture

  @package Path.expand("../../..", __DIR__)
  @env [{"MIX_ENV", "dev"}, {"MIX_DEPS_PATH", nil}, {"MIX_BUILD_PATH", nil}]

  describe "a new Phoenix project" do
    @describetag :scratch_project
    @describetag timeout: 600_000

    setup do
      dir = Path.join(System.tmp_dir!(), "gatehouse-phx-#{System.unique_integer([:positive])}")
      File.mkdir_p!(dir)
      on_exit(fn -> File.rm_rf!(dir) end)

      if {:ok, []} == phx_new_archives(),
        do: flunk("phx.new is missing: run `mix archive.install hex phx_new --force`")

      # A load the test sets (`testing/FR-1348`): 0.5 under any ceiling, so the
      # red precommit below is never an overload red that waits up to 10
      # minutes for a calmer seat (`testing/FR-1349`) on a loaded machine.
      loadavg = Path.join(dir, "loadavg")
      File.write!(loadavg, "0.5 0.5 0.5\n")

      env =
        @env ++
          [
            {"GATEHOUSE_LOADAVG", loadavg},
            {"GATEHOUSE_SEAT_CPUS", "14"},
            {"GATEHOUSE_LOAD_PER_CPU", nil}
          ]

      {:ok, app: phoenix(dir, env), env: env}
    end

    @tag subject: ["verification/FR-081/S1", "verification/FR-081/S2"]
    test "the installer leaves a new Phoenix project gated", %{app: app, env: env} do
      assert {output, 0} = mix(app, ["precommit"], env)
      assert output =~ "precommit:"

      {config, _} = Code.eval_file(Path.join(app, ".gatehouse.exs"))

      for {_kind, globs} <- config[:bookkeeping][:kinds], glob <- globs do
        sample = glob |> String.replace("**/", "") |> String.replace("*", "sample")
        {attr, 0} = System.cmd("git", ["check-attr", "merge", "--", sample], cd: app)
        assert attr =~ "merge: bookkeeping", "#{glob}: #{attr}"
      end

      {driver, 0} = System.cmd("git", ["config", "merge.bookkeeping.driver"], cd: app)
      assert driver =~ "priv/bookkeeping_merge.exs"

      File.write!(Path.join(app, "lib/unformatted.ex"), "defmodule   Unformatted do\nend\n")
      assert {output, status} = mix(app, ["precommit"], env)
      assert status != 0
      assert output =~ "lib/unformatted.ex"
      assert output =~ "mix format"
    end
  end

  defp phx_new_archives do
    {:ok, Path.wildcard(Path.join(Mix.path_for(:archives), "phx_new-*"))}
  end

  defp phoenix(dir, env) do
    assert {_, 0} =
             mix(
               dir,
               ~w(phx.new scratch --no-install --no-ecto --no-assets --no-mailer
                 --no-dashboard --no-gettext),
               env
             )

    app = Path.join(dir, "scratch")
    file = Path.join(app, "mix.exs")

    deps = """
    defp deps do
        [
          {:gatehouse, path: #{inspect(@package)}, only: [:dev, :test], runtime: false},
          {:igniter, "~> 0.6", only: [:dev, :test]},
    """

    File.write!(file, String.replace(File.read!(file), ~r/defp deps do\n\s*\[\n/, deps <> "\n"))
    assert {_, 0} = mix(app, ["deps.get"], env)
    git(app, ["init", "-b", "main", "-q"])
    git(app, ["add", "-A"])
    git(app, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "new"])
    assert {output, 0} = mix(app, ["gatehouse.install", "--yes"], env)
    assert output =~ "gatehouse"
    app
  end

  defp with_openspec(files \\ %{}) do
    test_project(files: files)
    |> Igniter.Project.Deps.add_dep({:gatehouse_openspec, "~> 0.2"})
    |> apply_igniter!()
  end

  defp settings(igniter), do: igniter |> source(".claude/settings.json") |> JSON.decode!()

  @tag scenario: "testing/FR-1137/S1"
  test "with gatehouse_openspec and no settings the install enables the plugin and its hooks" do
    settings = settings(install(with_openspec()))

    assert settings["enabledPlugins"]["gatehouse-openspec@gatehouse"] == true
    assert settings["extraKnownMarketplaces"]["gatehouse"]["source"]["source"] == "github"

    hooks =
      Path.join(@package, "../gatehouse_openspec/priv/claude_plugin/hooks/hooks.json")
      |> File.read!()
      |> JSON.decode!()

    assert [_ | _] =
             for(
               group <- hooks["hooks"]["PreToolUse"],
               group["matcher"] == "Bash",
               hook <- group["hooks"],
               do: hook["command"]
             )
  end

  test "existing settings and a disabled plugin entry stay" do
    existing =
      ~s({"enabledPlugins": {"gatehouse-openspec@gatehouse": false, "elixir@elixir": true}, "hooks": {"Stop": []}}\n)

    settings = settings(install(with_openspec(%{".claude/settings.json" => existing})))

    assert settings["enabledPlugins"] == %{
             "gatehouse-openspec@gatehouse" => false,
             "elixir@elixir" => true
           }

    assert settings["hooks"] == %{"Stop" => []}
  end

  @tag subject: "Mix.Tasks.Gatehouse.Install/names-the-elixir-plugin-hook"
  test "an enabled elixir plugin is named in the report and stays enabled" do
    existing = ~s({"enabledPlugins": {"elixir@elixir": true}}\n)
    igniter = install(with_openspec(%{".claude/settings.json" => existing}))

    assert settings(igniter)["enabledPlugins"]["elixir@elixir"] == true
    assert [notice] = Enum.filter(igniter.notices, &(&1 =~ "elixir@elixir"))
    assert notice =~ "pre-commit"

    plain = install(with_openspec())
    refute Enum.any?(plain.notices, &(&1 =~ "elixir@"))
  end

  test "without gatehouse_openspec the install leaves the Claude settings alone" do
    refute_creates(install(), ".claude/settings.json")
  end

  defp mix(dir, args, env),
    do: System.cmd("mix", args, cd: dir, env: env, stderr_to_stdout: true)
end
