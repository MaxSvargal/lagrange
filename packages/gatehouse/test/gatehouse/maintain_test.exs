defmodule Gatehouse.MaintainTest do
  @moduledoc "`Gatehouse.Maintain`: the maintenance pass on a local branch (`testing/FR-302`)."
  use ExUnit.Case, async: true

  alias Gatehouse.Maintain

  @date ~D[2026-10-29]
  @branch "maintenance/2026-10-29"

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp_dir} do
    root = Path.join(tmp_dir, "repo")
    remote = Path.join(tmp_dir, "remote.git")
    File.mkdir_p!(Path.join(root, "lib"))
    File.write!(Path.join(root, ".gitignore"), "/_build/\n")
    File.write!(Path.join(root, "a.ceiling"), "x 5\ny 2\n")

    File.write!(
      Path.join(root, "surface.baseline"),
      "dead Shop.Cart.old/0\ndead Shop.Cart.older/1\n"
    )

    File.write!(Path.join(root, "lib/cart.ex"), cart())

    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "user.email", "maintain@example.com"])
    git!(root, ["config", "user.name", "Maintain"])
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Start"])
    git!(root, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "origin", remote])
    git!(root, ["push", "-q", "origin", "main"])

    %{root: root, remote: remote}
  end

  @tag subject: "testing/FR-302/S1"
  test "a failing bump is left out and named; the lowering ratchet is committed", %{root: root} do
    steps = [
      {"ceilings", run: ["printf 'x 3\\ny 4\\nz 1\\n' > a.ceiling"], keep: :lowering},
      {"deps.update", run: ["echo bumped > mix.lock"]}
    ]

    assert {:ok, summary} =
             Maintain.run(root, date: @date, steps: steps, gate: "! test -f mix.lock")

    assert [%{step: "ceilings"}] = summary.commits
    assert [%{step: "deps.update", reason: reason}] = summary.failed
    assert reason =~ "! test -f mix.lock exited 1"

    assert subjects(root, @branch) == ["Maintain: ceilings", "Start"]
    assert git!(root, ["show", "#{@branch}:a.ceiling"]) == "x 3\ny 2\n"

    assert File.read!(Path.join(root, "_build/maintenance/2026-10-29.txt")) =~
             "left out deps.update"
  end

  @tag subject: "testing/FR-302/S1"
  test "a rolled-back step that changed mix.lock restores deps to the lock", %{
    root: root,
    tmp_dir: tmp_dir
  } do
    marker = mix_project(root, tmp_dir)
    steps = [{"deps.update", run: ["echo bumped > mix.lock"]}]

    assert {:ok, %{failed: [%{step: "deps.update"}]}} =
             Maintain.run(root, date: @date, steps: steps, gate: "false")

    assert File.read!(marker) == "deps.get"
    assert File.read!(Path.join(root, "mix.lock")) == "%{}\n"
  end

  @tag subject: "testing/FR-302/S2"
  test "returning to the start branch after a committed bump restores deps to its lock", %{
    root: root,
    tmp_dir: tmp_dir
  } do
    marker = mix_project(root, tmp_dir)
    steps = [{"deps.update", run: ["echo bumped > mix.lock"]}]

    assert {:ok, %{commits: [%{step: "deps.update"}]}} =
             Maintain.run(root, date: @date, steps: steps, gate: "true")

    assert File.read!(marker) == "deps.get"
    assert File.read!(Path.join(root, "mix.lock")) == "%{}\n"
  end

  @tag subject: "testing/FR-938/S2"
  test "the deps.update step rewrites the prebuilt lock with its writer in the same commit", %{
    root: root,
    tmp_dir: tmp_dir
  } do
    mix_project(root, tmp_dir, """
    defmodule Mix.Tasks.LagrangeGen.Prewarm.Lock do
      use Mix.Task
      def run(args), do: File.write!("docker/sandbox-prewarm/mix.lock", Enum.join(args, " "))
    end
    """)

    File.mkdir_p!(Path.join(root, "docker/sandbox-prewarm"))
    File.write!(Path.join(root, "docker/sandbox-prewarm/mix.lock"), "%{}\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Template"])

    steps = [List.keyfind(Maintain.steps(), "deps.update", 0)]
    assert {:ok, summary} = Maintain.run(root, date: @date, steps: steps, gate: "true")

    assert [%{step: "deps.update"}] = summary.commits
    assert git!(root, ["show", "#{@branch}:docker/sandbox-prewarm/mix.lock"]) == "--write"
  end

  @tag subject: "testing/FR-302/S1"
  test "a deps step is left out while deps is a shared symlink; later steps still run", %{
    root: root
  } do
    shared = outside_tmp("maintain-shared-deps")
    File.ln_s!(shared, Path.join(root, "deps"))
    File.write!(Path.join(root, ".gitignore"), "/_build/\n/deps\n")
    git!(root, ["commit", "-qam", "Ignore deps"])

    steps = [
      {"deps.update", run: ["mix deps.update --all"]},
      {"touch", run: ["echo 1 > new.txt"]}
    ]

    assert {:ok, summary} = Maintain.run(root, date: @date, steps: steps, gate: "true")
    assert [%{step: "deps.update", reason: reason}] = summary.failed
    assert reason =~ "deps is a symlink"
    assert [%{step: "touch"}] = summary.commits
    assert File.ls!(shared) == []
  end

  @tag subject: "testing/FR-302/S2"
  test "nothing is published: only the new branch moves", %{root: root, remote: remote} do
    before = {refs(root, ["main"]), git!(root, ["ls-remote", remote])}

    assert {:ok, _summary} =
             Maintain.run(root,
               date: @date,
               steps: [{"touch", run: ["echo 1 > new.txt"]}],
               gate: "true"
             )

    assert {refs(root, ["main"]), git!(root, ["ls-remote", remote])} == before
    assert branches(root) == ["main", @branch]
    assert git!(root, ["symbolic-ref", "--short", "HEAD"]) == "main\n"
    assert git!(root, ["status", "--porcelain"]) == ""
    assert subjects(root, @branch) == ["Maintain: touch", "Start"]
  end

  @tag subject: "testing/FR-302/S4"
  test "a second run the same day changes nothing and names the branch", %{root: root} do
    git!(root, ["branch", @branch])
    before = refs(root, ["main", @branch])

    assert {:error, reason} =
             Maintain.run(root, date: @date, steps: [{"touch", run: ["echo 1 > new.txt"]}])

    assert reason =~ @branch
    assert refs(root, ["main", @branch]) == before
    refute File.exists?(Path.join(root, "new.txt"))
  end

  @tag subject: "testing/FR-302/S4"
  test "a dirty tree changes nothing and names the dirty paths", %{root: root} do
    File.write!(Path.join(root, "a.ceiling"), "x 1\n")

    assert {:error, reason} = Maintain.run(root, date: @date, steps: [])
    assert reason =~ "a.ceiling"
    assert branches(root) == ["main"]
    assert File.read!(Path.join(root, "a.ceiling")) == "x 1\n"
  end

  @tag subject: "testing/FR-302/S5"
  test "dead functions are deleted one commit each; a breaking one is named", %{root: root} do
    dead = fn _root ->
      for {name, arity} <- [old: 0, older: 1],
          do: %{package: ".", path: "lib/cart.ex", module: Shop.Cart, name: name, arity: arity}
    end

    steps = [{"dead functions", keep: :deletions}]
    gate = "grep -q 'def older' lib/cart.ex || grep -q 'def old(' lib/cart.ex"

    assert {:ok, summary} = Maintain.run(root, date: @date, steps: steps, gate: gate, dead: dead)

    assert [%{step: "delete Shop.Cart.old/0"}] = summary.commits
    assert [%{step: "delete Shop.Cart.older/1", reason: reason}] = summary.failed
    assert reason =~ "exited 1"
    assert subjects(root, @branch) == ["Maintain: delete Shop.Cart.old/0", "Start"]

    source = git!(root, ["show", "#{@branch}:lib/cart.ex"])
    refute source =~ "def old("
    refute source =~ "The old total"
    assert source =~ "def older(cart)"
    assert source =~ "def total(cart)"
    assert git!(root, ["show", "#{@branch}:surface.baseline"]) == "dead Shop.Cart.older/1\n"
  end

  test "delete/4 drops each clause and the attributes above it, and nothing else" do
    assert {:ok, source} = Maintain.Delete.delete(cart(), Shop.Cart, :older, 1)

    assert source == """
           defmodule Shop.Cart do
             @moduledoc "A cart."

             @doc "The total."
             def total(cart), do: cart

             @doc "The old total."
             @spec old() :: :ok
             def old, do: :ok
           end
           """

    assert Maintain.Delete.delete(cart(), Shop.Cart, :missing, 0) == :error
  end

  defp cart do
    """
    defmodule Shop.Cart do
      @moduledoc "A cart."

      @doc "The total."
      def total(cart), do: cart

      @doc "The old total."
      @spec old() :: :ok
      def old, do: :ok

      @doc \"\"\"
      The older total.
      \"\"\"
      @spec older(term()) :: term()
      def older(cart) when is_map(cart) do
        cart
      end

      def older(cart), do: cart
    end
    """
  end

  defp mix_project(root, tmp_dir, extra \\ "") do
    marker = Path.join(tmp_dir, "deps_get")

    File.write!(
      Path.join(root, "mix.exs"),
      extra <>
        """
        defmodule Shop.MixProject do
          use Mix.Project
          def project, do: [app: :shop, version: "0.1.0", deps: deps()]
          defp deps, do: (File.write!(#{inspect(marker)}, Enum.join(System.argv(), " ")); [])
        end
        """
    )

    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Mix"])
    marker
  end

  defp git!(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  defp subjects(root, ref),
    do: root |> git!(["log", "--format=%s", ref]) |> String.split("\n", trim: true)

  defp refs(root, names), do: Enum.map(names, &git!(root, ["rev-parse", &1]))

  defp branches(root),
    do: root |> git!(["branch", "--format=%(refname:short)"]) |> String.split("\n", trim: true)

  defp outside_tmp(prefix) do
    dir = Path.join(System.tmp_dir!(), "#{prefix}-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)
    {real, 0} = System.cmd("realpath", [dir])
    String.trim(real)
  end
end
