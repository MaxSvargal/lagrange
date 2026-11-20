defmodule Gatehouse.SourceRules.TestIntegrityCodeGlobsTest do
  @moduledoc "A product names the implementation files of the rewrite check (`verification/FR-1303`)."
  # protects: the `integrity: [code: globs]` setting of Gatehouse.SourceRules.TestIntegrity
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.SourceRules.TestIntegrity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @test_file "test/gates/x_test.exs"
  @tool_file "tools/gates/x.ex"

  @tests "defmodule XTest do\n  use ExUnit.Case\n\n  test \"x\" do\n    assert X.run() == 1\n  end\nend\n"

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => "[]\n",
      @tool_file => "defmodule X do\n  def run, do: 1\nend\n",
      @test_file => @tests
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, @test_file, String.replace(@tests, "== 1", "== 1.0"))
    put!(dir, @tool_file, "defmodule X do\n  def run, do: 1.0\nend\n")
    :ok
  end

  @tag scenario: "verification/FR-1303/S1"
  test "a tools file counts as code under `code:` naming tools", %{tmp_dir: dir} do
    config = [integrity: [code: ["lib/**", "priv/**", "tools/**"]]]

    assert TestIntegrity.run(dir, actor: :agent, config: config) == :ok
  end

  @tag scenario: "verification/FR-1303/S2"
  test "without `code:` the same diff is a rewrite and the message names the default dirs", %{
    tmp_dir: dir
  } do
    assert {:error, text} = TestIntegrity.run(dir, actor: :agent, config: [])
    assert text =~ "#{@test_file}: an existing test changed"
    assert text =~ "lib/"
    assert text =~ "priv/"
    assert text =~ ".githooks/"
  end

  test "a `code:` list that misses the changed file still blocks and the message names its globs",
       %{tmp_dir: dir} do
    config = [integrity: [code: ["lib/**", "src/**"]]]

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent, config: config)
    assert text =~ "lib/**"
    assert text =~ "src/**"
    refute text =~ ".githooks/"
  end
end
