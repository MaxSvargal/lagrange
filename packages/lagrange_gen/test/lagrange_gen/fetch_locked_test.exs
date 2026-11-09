defmodule LagrangeGen.FetchLockedTest do
  @moduledoc "A fresh checkout's first test run has its dependencies (`testing/FR-1009`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @template Path.expand("../../priv/base/mix.exs.eex", __DIR__)
  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET)

  defp fetch_locked do
    [step] = Regex.run(~r/^  # .*?\n  defp fetch_locked\(.*?^  end\n/ms, File.read!(@template))
    step
  end

  defp product(dir) do
    files = %{
      "mix.exs" => """
      defmodule Fixture.MixProject do
        use Mix.Project

        def project,
          do: [
            app: :fixture,
            version: "0.1.0",
            deps: [{:pkg, path: "pkg", env: Mix.env()}],
            aliases: [test: [&fetch_locked/1, "test"]]
          ]

      #{fetch_locked()}end
      """,
      "pkg/mix.exs" => """
      defmodule Pkg.MixProject do
        use Mix.Project
        def project, do: [app: :pkg, version: "0.1.0", deps: [{:nimble_options, "~> 1.0", only: :test}]]
      end
      """,
      "test/test_helper.exs" => "ExUnit.start()\n",
      "test/fixture_test.exs" => """
      defmodule FixtureTest do
        use ExUnit.Case
        test "the test-only dependency loads", do: assert({:ok, []} = NimbleOptions.validate([], []))
      end
      """
    }

    for {path, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), body)
    end

    dir
  end

  defp mix(dir, args, env \\ []) do
    System.cmd("mix", args,
      cd: dir,
      env: Enum.map(@cleared, &{&1, nil}) ++ [{"HEX_OFFLINE", "1"} | env],
      stderr_to_stdout: true
    )
  end

  @tag subject: "testing/FR-1009/S1"
  test "the first mix test after a dev fetch fetches the test-only dependency and runs", %{
    tmp_dir: tmp
  } do
    dir = product(tmp)
    {_out, 0} = mix(dir, ["deps.get"], [{"MIX_ENV", "test"}])
    File.rm_rf!(Path.join(dir, "deps"))
    {_out, 0} = mix(dir, ["deps.get"])
    refute File.dir?(Path.join(dir, "deps/nimble_options"))

    assert {out, 0} = mix(dir, ["test"])
    assert out =~ "* Getting nimble_options"
    assert out =~ "Result: 1 passed"
  end

  @tag subject: "testing/FR-1009/S2"
  test "a complete checkout fetches nothing before its tests", %{tmp_dir: tmp} do
    dir = product(tmp)
    {_out, 0} = mix(dir, ["deps.get"], [{"MIX_ENV", "test"}])
    {_out, 0} = mix(dir, ["deps.get"])

    assert {out, 0} = mix(dir, ["test"])
    assert out =~ "Result: 1 passed"
    refute out =~ "Resolving Hex dependencies"
  end

  @tag subject: "LagrangeGen/aliases-start-with-the-fetch"
  test "a generated app's test, precommit and prepush aliases start with the fetch" do
    template = File.read!(@template)

    for name <- ~w(test precommit prepush),
        do: assert(template =~ ~r/^        #{name}: \[&fetch_locked\/1, /m)
  end
end
