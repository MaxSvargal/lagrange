defmodule Gatehouse.SourceRules.TelemetryTest do
  @moduledoc "The telemetry rule reports in every env (`testing/FR-1048`)."
  # guards: Gatehouse.SourceRules.Telemetry
  # Sync: node_cwd -- `mix gatehouse.run` reads `.gatehouse.exs` from the working directory.
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  defmodule Raising do
    @moduledoc false
    def events, do: raise(ArgumentError, ":product under :lagrange_kernel is not set")
  end

  defp lines do
    receive do
      {:mix_shell, :info, ["{" <> _ = line]} -> [line | lines()]
      {:mix_shell, _kind, _message} -> lines()
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1048/S1"
  test "a declaring module whose events/0 raises is a finding, and the gate goes on",
       %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => """
      [
        source_rules: [
          modules: [Gatehouse.SourceRules.Telemetry],
          lib: "lib/**/*.ex",
          seams: "seams.exs"
        ],
        gates: [precommit: [:source_rules, :format]]
      ]
      """,
      "seams.exs" => inspect(%{"telemetry_declared" => [Raising]}),
      ".formatter.exs" => ~s([inputs: ["lib/**/*.ex"]]\n),
      "lib/a.ex" => """
      defmodule A do
        def f, do: :telemetry.execute([:app, :done], %{})
      end
      """
    })

    Mix.Task.reenable("format")

    File.cd!(dir, fn ->
      assert_raise Mix.Error, fn -> Mix.Tasks.Gatehouse.Run.run(["precommit", "--json"]) end
    end)

    results = Map.new(lines(), &{JSON.decode!(&1)["name"], JSON.decode!(&1)})

    assert %{"status" => "failed", "findings" => [finding]} = results["source_rules"]
    assert %{"file" => "seams.exs", "line" => nil, "message" => message} = finding
    assert message =~ "#{inspect(Raising)}.events/0 raised"
    assert message =~ "(ArgumentError) :product under :lagrange_kernel is not set"
    refute message =~ "exited"
    assert %{"status" => "ok"} = results["format"]
  end

  @tag scenario: "testing/FR-1048/S2"
  test "Lagrange's tree gives the same telemetry findings in dev and in test" do
    root = Gatehouse.Config.root()
    assert File.regular?(Path.join(root, "ops/seams.exs"))

    script = """
    root = File.cwd!()
    found = Gatehouse.SourceRules.findings([Gatehouse.SourceRules.Telemetry], root, "telemetry_declared", config_root: root)
    IO.puts("findings: " <> inspect(Enum.map(found, &Map.take(&1, [:file, :line, :message]))))
    """

    [dev, test] =
      for env <- ["dev", "test"] do
        {out, status} =
          System.cmd("mix", ["run", "--no-start", "-e", script],
            cd: root,
            env: [{"MIX_ENV", env}],
            stderr_to_stdout: true
          )

        assert status == 0, "MIX_ENV=#{env}:\n#{out}"
        [findings] = Regex.run(~r/^findings: .*$/m, out)
        findings
      end

    assert dev == "findings: []"
    assert test == dev
  end
end
