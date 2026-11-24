defmodule Gatehouse.SourceRules.TestIntegrityKitsTest do
  @moduledoc "An assertion moved from test support into a test kit is moved (`verification/FR-1401`)."
  # protects: the `integrity: [kits: globs]` setting of Gatehouse.SourceRules.TestIntegrity
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.SourceRules.TestIntegrity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @support "packages/p/test/support/p/kit.ex"
  @kit "packages/p/test_kit/p/kit.ex"
  @code "packages/p/lib/p.ex"

  @source "defmodule P.Kit do\n  def check(x), do: assert(x == 1)\nend\n"

  @config [
    tests: ["packages/*/test/**/*.{ex,exs}"],
    integrity: [kits: ["packages/*/test_kit/**/*.ex"]]
  ]

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => "[]\n",
      @code => "defmodule P do\nend\n",
      @support => @source
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    git!(dir, ["rm", "-q", @support])
    put!(dir, @code, "defmodule P do\n  def p, do: 1\nend\n")
    :ok
  end

  @tag scenario: "verification/FR-1401/S1"
  test "a support file moved into a kit keeps its assertion lines", %{tmp_dir: dir} do
    put!(dir, @kit, "if Mix.env() == :test do\n  " <> String.replace(@source, "\n  ", "\n    "))

    assert TestIntegrity.run(dir, actor: :agent, config: @config) == :ok

    assert {:error, text} =
             TestIntegrity.run(dir, actor: :agent, config: Keyword.delete(@config, :integrity))

    assert text =~ "#{@support}: 1 assertion lines removed and 0 added"
  end

  @tag scenario: "verification/FR-1401/S2"
  test "a kit that does not carry the assertion leaves the loss a finding", %{tmp_dir: dir} do
    put!(dir, @kit, "defmodule P.Kit do\n  def check(x), do: x == 1\nend\n")

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent, config: @config)
    assert text =~ "#{@support}: 1 assertion lines removed and 0 added"
    refute text =~ @kit
  end
end
