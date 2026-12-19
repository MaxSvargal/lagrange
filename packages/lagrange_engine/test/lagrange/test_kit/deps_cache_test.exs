defmodule Lagrange.TestKit.GeneratedApp.DepsCacheTest do
  @moduledoc "`testing/FR-042/S2`: a changed lockfile builds its own dependency cache."
  use ExUnit.Case, async: true

  alias Lagrange.TestKit.GeneratedApp
  alias Lagrange.TestKit.GeneratedApp.DepsCache

  defp tmp!(tmp_dir, name) do
    dir = Path.join(tmp_dir, name)
    File.mkdir_p!(dir)
    dir
  end

  defp project!(dir, version) do
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Pinned.MixProject do
      use Mix.Project
      def project, do: [app: :pinned, version: "0.1.0", deps: [{:jason, "~> 1.4"}]]
    end
    """)

    File.write!(Path.join(dir, "mix.lock"), """
    %{
      "jason": {:hex, :jason, "#{version}", "", [:mix], [], "hexpm", ""},
    }
    """)

    dir
  end

  defp fake_fetch(dir, _env) do
    {lock, _binding} = Code.eval_file(Path.join(dir, "mix.lock"))

    for {name, {:hex, _pkg, version, _, _, _, _, _}} <- lock do
      target = Path.join([dir, "deps", to_string(name)])
      File.mkdir_p!(target)
      File.write!(Path.join(target, "VERSION"), version)
    end

    {"fetched", 0}
  end

  @tag scenario: "testing/FR-042/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a changed lockfile builds a second cache keyed on it, and a later app resolves the new version",
       %{tmp_dir: tmp_dir} do
    root = tmp!(tmp_dir, "generated-deps")
    opts = [root: root, fetch: &fake_fetch/2, seed: false]

    old = project!(Path.join(tmp!(tmp_dir, "old"), "app"), "1.4.4")
    assert {:built, old_dir} = DepsCache.ensure(old, opts)
    assert {:reused, ^old_dir} = DepsCache.ensure(old, opts)

    new = project!(Path.join(tmp!(tmp_dir, "new"), "app"), "1.4.5")
    assert {:built, new_dir} = DepsCache.ensure(new, opts)
    refute new_dir == old_dir, "a changed lockfile reused the old cache"
    assert Path.basename(new_dir) == DepsCache.key(File.read!(Path.join(new, "mix.lock")))

    app = project!(Path.join(tmp!(tmp_dir, "later"), "app"), "1.4.5")
    env = DepsCache.clone_into!(new_dir, app)
    assert {"HEX_OFFLINE", "1"} in env
    assert File.read!(Path.join([app, "deps", "jason", "VERSION"])) == "1.4.5"
  end

  @tag scenario: "testing/FR-042/S2"
  @tag subject: "Lagrange.TestKit.GeneratedApp.clone_dependencies/1/path-resource-runtime"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a cached build includes the resource runtime supplied by path outside mix.lock",
       %{tmp_dir: dir} do
    mix = Path.join(dir, "mix.exs")
    lock = Path.join(dir, "mix.lock")

    File.write!(
      mix,
      ~s|[{:jason, "~> 1.4"}, {:lagrange_resource, path: "vendor/lagrange_resource"}]|
    )

    File.write!(lock, "%{}\n")
    assert :ok = GeneratedApp.with_test_deps(dir)
    pinned = File.read!(mix)
    assert :ok = GeneratedApp.with_test_deps(dir)
    assert File.read!(mix) == pinned
    assert :ok = GeneratedApp.clone_dependencies(dir)

    for name <- ~w(ash_state_machine picosat_elixir) do
      assert pinned =~ "{:#{name},"
      assert Map.has_key?(Mix.Dep.Lock.read(lock), String.to_existing_atom(name))
    end

    for app <- [:lagrange_resource, :gatehouse, :gatehouse_seat] do
      name = Atom.to_string(app)
      ebin = Path.join([dir, "_build", "test", "lib", name, "ebin"])
      assert {:ok, [{:application, ^app, spec}]} = :file.consult(Path.join(ebin, "#{name}.app"))
      assert [module | _] = Keyword.fetch!(spec, :modules)
      assert File.regular?(Path.join(ebin, "#{module}.beam"))
    end
  end
end
