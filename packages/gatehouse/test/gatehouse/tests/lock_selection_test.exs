# protects: testing/FR-1494
defmodule Gatehouse.Tests.LockSelectionTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @x "test/app/x_test.exs"
  @y "test/app/y_test.exs"

  defp settings(globals) do
    """
    [
      tests: [
        sources: ["lib/**/*.ex", "apps/*/lib/**/*.ex"],
        tests: ["test/**/*_test.exs", "apps/*/test/**/*_test.exs"],
        #{globals}store: "p-test-passes"
      ]
    ]
    """
  end

  defp dep!(dir) do
    File.mkdir_p!(dir)

    GitFixture.repo!(dir, %{
      "mix.exs" => "defmodule Dep.MixProject do\nend\n",
      "lib/dep/a.ex" => "defmodule Dep.A do\n  def go, do: 1\nend\n",
      "lib/dep/b.ex" => "defmodule Dep.B do\n  def go, do: 1\nend\n"
    })

    old = head(dir)
    GitFixture.put!(dir, "lib/dep/a.ex", "defmodule Dep.A do\n  def go, do: 2\nend\n")
    GitFixture.put!(dir, "README.md", "dep\n")
    GitFixture.commit!(dir, "a moves")
    {old, head(dir)}
  end

  defp lock(entries) do
    body = Enum.map_join(entries, ",\n", fn {name, entry} -> ~s(  "#{name}": #{entry}) end)
    "%{\n" <> body <> "\n}\n"
  end

  defp git_entry(rev), do: ~s|{:git, "https://example.com/dep.git", "#{rev}", []}|

  defp hex_entry(version),
    do: ~s|{:hex, :jason, "#{version}", "00", [:mix], [], "hexpm", "00"}|

  defp head(dir), do: dir |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()

  # A project whose app module references `Dep.A`; the X test reaches it
  # through the app, the Y test names only `Dep.B`.
  defp single!(root, globals) do
    {old, new} = dep!(Path.join(root, "deps/dep"))

    GitFixture.repo!(root, %{
      ".gitignore" => "deps/\n",
      ".gatehouse.exs" => settings(globals),
      "mix.exs" => "defmodule App.MixProject do\n  defp deps, do: [{:dep, git: \"x\"}]\nend\n",
      "mix.lock" => lock(dep: git_entry(old)),
      "lib/app/x.ex" => "defmodule App.X do\n  def go, do: Dep.A.go()\nend\n",
      @x => "defmodule App.XTest do\n  use ExUnit.Case\n  test \"x\", do: App.X.go()\nend\n",
      @y => "defmodule App.YTest do\n  use ExUnit.Case\n  test \"y\", do: Dep.B.go()\nend\n"
    })

    {old, new}
  end

  defp select(root, mode) do
    graph = Closure.build(root, mode: mode, ports: %{})
    Affected.select(root, ["--since", "main", "--explain", "--dry-run"], graph: graph)
    lines()
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  for {mode, globals, label} <- [
        {:module, "", "the default globals"},
        {:node, ~s|globals: ["mix.lock", "config/**"],\n      |, "a product listing mix.lock"}
      ] do
    @tag scenario: "testing/FR-1494/S1"
    test "a pin bump selects what loads the changed module, #{mode} closure, #{label}",
         %{tmp_dir: root} do
      {_old, new} = single!(root, unquote(globals))
      GitFixture.put!(root, "mix.lock", lock(dep: git_entry(new)))

      assert select(root, unquote(mode)) == [
               "1 of 2 test files selected",
               "  #{@x}  <- mix.lock dep: lib/dep/a.ex"
             ]
    end
  end

  # Two apps: `one` depends on the git dependency and on `jason` through
  # `two`'s sibling, `three` on neither.
  defp umbrella!(root, old_rev) do
    GitFixture.repo!(root, %{
      ".gitignore" => "deps/\n",
      ".gatehouse.exs" => settings("app_depth: 2, "),
      "mix.exs" => "defmodule Root.MixProject do\nend\n",
      "mix.lock" => lock(dep: git_entry(old_rev), jason: hex_entry("1.0.0")),
      "apps/one/mix.exs" =>
        "defmodule One.MixProject do\n  defp deps, do: [{:two, in_umbrella: true}, {:dep, git: \"x\"}]\nend\n",
      "apps/two/mix.exs" =>
        "defmodule Two.MixProject do\n  def project, do: [app: :two, deps: [{:jason, \"~> 1.0\"}]]\nend\n",
      "apps/three/mix.exs" => "defmodule Three.MixProject do\nend\n",
      "apps/one/test/one_test.exs" => "defmodule OneTest do\n  use ExUnit.Case\nend\n",
      "apps/two/test/two_test.exs" => "defmodule TwoTest do\n  use ExUnit.Case\nend\n",
      "apps/three/test/three_test.exs" => "defmodule ThreeTest do\n  use ExUnit.Case\nend\n"
    })
  end

  @tag scenario: "testing/FR-1494/S2"
  test "an unreadable revision selects the apps that depend on the dependency",
       %{tmp_dir: root} do
    {_old, new} = dep!(Path.join(root, "deps/dep"))
    umbrella!(root, String.duplicate("f", 40))
    GitFixture.put!(root, "mix.lock", lock(dep: git_entry(new), jason: hex_entry("1.0.0")))

    assert select(root, :module) == [
             "1 of 3 test files selected",
             "  apps/one/test/one_test.exs  <- mix.lock dep: revision unreadable"
           ]
  end

  @tag scenario: "testing/FR-1494/S2"
  test "a Hex entry selects every app that reaches it", %{tmp_dir: root} do
    {old, _new} = dep!(Path.join(root, "deps/dep"))
    umbrella!(root, old)
    GitFixture.put!(root, "mix.lock", lock(dep: git_entry(old), jason: hex_entry("1.1.0")))

    assert select(root, :node) == [
             "2 of 3 test files selected",
             "  apps/one/test/one_test.exs  <- mix.lock jason: hex",
             "  apps/two/test/two_test.exs  <- mix.lock jason: hex"
           ]
  end
end
