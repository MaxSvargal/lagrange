defmodule Ops.CanaryTest do
  @moduledoc "`mix lagrange.canary` builds each product at the Lagrange checkout and reports it (`testing/FR-295`, `testing/FR-1044`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mix """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [app: :fixture, version: "0.0.0", aliases: [precommit: ["compile"], test: ["compile"]]]
  end
  """

  @failing_precommit """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [
        app: :fixture,
        version: "0.0.0",
        aliases: [
          precommit: fn _ ->
            Mix.raise("precommit: 1 failed, 0 skipped: openspec.ash.sync")
          end,
          test: fn _ -> File.write!("tests.ran", "") end
        ]
      ]
  end
  """

  @failing_suite """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [
        app: :fixture,
        version: "0.0.0",
        aliases: [
          precommit: fn _ ->
            Mix.raise("precommit: 1 failed, 0 skipped: openspec.ash.sync")
          end,
          test: fn _ -> Mix.raise("1 test, 1 failure: Fixture.SessionTest") end
        ]
      ]
  end
  """

  @recording_precommit """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [
        app: :fixture,
        version: "0.0.0",
        aliases: [precommit: &record/1, test: ["compile"]]
      ]

    defp record(args), do: File.write!("precommit.args", inspect(args))
  end
  """

  @skills_precommit """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [
        app: :fixture,
        version: "0.0.0",
        usage_rules: [],
        aliases: ["usage_rules.sync": &sync/1, precommit: &precommit/1, test: ["compile"]]
      ]

    defp sync(["--yes"]), do: File.write!("skills.synced", "")

    defp precommit(_args) do
      if !File.exists?("skills.synced"),
        do: Mix.raise("precommit: 1 failed, 0 skipped: usage_rules")
    end
  end
  """

  @lib """
  defmodule Fixture do
    @marker Path.join(System.fetch_env!("LAGRANGE_PATH"), "marker")
    @external_resource @marker
    @contents File.read!(@marker)
    def contents, do: @contents
  end
  """

  @hook %{
    "packages/gatehouse/priv/githooks/pre-push" =>
      "nohup mix lagrange.canary --after-push \"$head\" &\n"
  }

  defp repo(dir, files) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    for args <- [
          ["init", "--quiet", "--initial-branch=main"],
          ["add", "-A"],
          ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "--quiet", "-m", "fixture"]
        ],
        do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

    {sha, 0} = System.cmd("git", ["rev-parse", "--short", "HEAD"], cd: dir)
    String.trim(sha)
  end

  defp lagrange(tmp, files, mix \\ @mix, opts \\ []) do
    product = Path.join(tmp, "product")
    lagrange = Path.join(tmp, "lagrange")
    repo(product, %{"mix.exs" => mix, "lib/fixture.ex" => @lib, ".gitignore" => "/_build/\n"})
    canary = inspect(%{fixture: [git: product, ref: "main"] ++ opts})

    commit =
      repo(lagrange, Map.merge(files, %{"ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"}))

    {lagrange, commit}
  end

  @changelog "# Changelog\n\n## Unreleased\n\n### Breaking\n\n### Changes\n\n- Earlier.\n"

  # A range on top of `origin/main` that changes `gatehouse_openspec`'s `lib`
  # and adds `entry` under `heading` in its CHANGELOG, with a failing product.
  defp breaking_range(tmp, heading, entry) do
    package = "packages/gatehouse_openspec"

    {lagrange, _} =
      lagrange(
        tmp,
        %{
          "marker" => "here",
          "#{package}/mix.exs" => "defmodule G.MixProject, do: nil\n",
          "#{package}/lib/g.ex" => "defmodule G, do: nil\n",
          "#{package}/CHANGELOG.md" => @changelog
        },
        @failing_precommit
      )

    {_, 0} = System.cmd("git", ["update-ref", "refs/remotes/origin/main", "HEAD"], cd: lagrange)
    File.write!(Path.join(lagrange, "#{package}/lib/g.ex"), "defmodule G, do: def(g, do: 1)\n")

    File.write!(
      Path.join(lagrange, "#{package}/CHANGELOG.md"),
      String.replace(@changelog, "#{heading}\n\n", "#{heading}\n\n#{entry}\n")
    )

    for args <- [
          ["add", "-A"],
          ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "g"]
        ],
        do: {_, 0} = System.cmd("git", args, cd: lagrange, stderr_to_stdout: true)

    lagrange
  end

  @tag scenario: "testing/FR-1044/S1"
  test "a failing product names a changed package whose CHANGELOG gained no Breaking line",
       %{tmp_dir: tmp} do
    lagrange = breaking_range(tmp, "### Changes", "- `G.g/0` now returns 1.")

    assert {:warned, warning} = Ops.Canary.report(lagrange)
    assert warning =~ "fail fixture precommit: openspec.ash.sync"
    assert warning =~ "no Breaking entry: gatehouse_openspec"
  end

  @tag scenario: "testing/FR-1044/S2"
  test "a failing product with the Breaking entry present is reported as before",
       %{tmp_dir: tmp} do
    lagrange = breaking_range(tmp, "### Breaking", "- `G.g/0` now returns 1.")

    assert {:warned, warning} = Ops.Canary.report(lagrange)
    assert warning =~ "fail fixture precommit: openspec.ash.sync"
    refute warning =~ "Breaking"
  end

  @tag subject: "testing/FR-295/S1"
  test "a product the checkout breaks is reported with its failing step and the commit, and the step passes",
       %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{})

    assert {:warned, "fail fixture compile (lagrange " <> _} = Ops.Canary.report(lagrange, nil)
    assert_received {:mix_shell, :info, [report]}
    assert report =~ "canary: fail fixture compile (lagrange #{commit})"
    assert report =~ "marker"
  end

  @tag subject: "testing/FR-923/S1"
  test "a product whose precommit fails warns and names the product's failed step", %{
    tmp_dir: tmp
  } do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"}, @failing_precommit)

    assert Ops.Canary.report(lagrange, nil) ==
             {:warned, "fail fixture precommit: openspec.ash.sync (lagrange #{commit})"}
  end

  @tag subject: "testing/FR-295/S3"
  test "a product's suite runs and is reported when its precommit fails", %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"}, @failing_suite)

    assert {:warned, warned} = Ops.Canary.report(lagrange, nil)
    assert warned == "fail fixture precommit: openspec.ash.sync, test (lagrange #{commit})"
    assert_received {:mix_shell, :info, [report]}
    assert report =~ "precommit: openspec.ash.sync:\n"
    assert report =~ "test:\n"
    assert report =~ "1 test, 1 failure: Fixture.SessionTest"
  end

  @tag subject: "testing/FR-295/S3"
  test "a failed precommit does not keep the suite from running", %{tmp_dir: tmp} do
    {lagrange, _commit} = lagrange(tmp, %{"marker" => "here"}, @failing_precommit)
    dir = Path.join(tmp, "canary")

    assert [%{status: :fail}] = Ops.Canary.run(Ops.Canary.products(lagrange), lagrange, dir)
    assert File.exists?(Path.join(dir, "fixture/tests.ran"))
  end

  @tag scenario: "testing/FR-295/S4"
  test "a blocking product that fails fails the step", %{tmp_dir: tmp} do
    files = Map.put(@hook, "marker", "here")
    {lagrange, commit} = lagrange(tmp, files, @failing_suite, blocking: true)

    assert Ops.Canary.report(lagrange, nil) ==
             {:error,
              "a blocking product did not pass: " <>
                "fail fixture precommit: openspec.ash.sync, test (lagrange #{commit})"}
  end

  @tag subject: "testing/FR-295/S4"
  test "a blocking product that cannot be fetched fails the step", %{tmp_dir: tmp} do
    lagrange = Path.join(tmp, "lagrange")

    canary =
      inspect(%{fixture: [git: Path.join(tmp, "no-such-repo"), ref: "main", blocking: true]})

    commit = repo(lagrange, %{"ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"})

    assert {:error, "a blocking product did not pass: skipped fixture fetch (lagrange " <> rest} =
             Ops.Canary.report(lagrange, nil)

    assert rest == commit <> ")"
  end

  @tag subject: "testing/FR-923/product-unreachable"
  test "a product that cannot be fetched is skipped, not failed", %{tmp_dir: tmp} do
    lagrange = Path.join(tmp, "lagrange")
    canary = inspect(%{fixture: [git: Path.join(tmp, "no-such-repo"), ref: "main"]})
    commit = repo(lagrange, %{"ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"})

    assert {:skipped, "skipped fixture fetch (lagrange " <> ^commit <> ")"} =
             Ops.Canary.report(lagrange, nil)

    assert Ops.Canary.stamp(lagrange) == nil
  end

  @tag subject: "testing/FR-923/host-mirror"
  test "a product the host mirrors is fetched from the mirror, not from its declared address",
       %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"})
    product = Path.join(tmp, "product")
    mirrors = Path.join(tmp, "mirrors")
    File.mkdir_p!(mirrors)

    {_, 0} =
      System.cmd("git", ["clone", "--quiet", "--bare", product, Path.join(mirrors, "fixture.git")])

    File.rename!(product, Path.join(tmp, "moved"))
    dir = Path.join(tmp, "canary")

    assert [%{status: :skipped, step: "fetch"}] =
             Ops.Canary.run(Ops.Canary.products(lagrange, nil), lagrange, dir)

    File.rm_rf!(dir)

    assert [%{status: :ok} = result] =
             Ops.Canary.run(Ops.Canary.products(lagrange, mirrors), lagrange, dir)

    assert Ops.Canary.line(result) == "ok fixture test (lagrange #{commit})"
  end

  @tag subject: "testing/FR-923/host-mirror"
  test "a product the mirror directory lacks keeps its declared address", %{tmp_dir: tmp} do
    {lagrange, _commit} = lagrange(tmp, %{"marker" => "here"})
    mirrors = Path.join(tmp, "mirrors")
    File.mkdir_p!(mirrors)
    products = Ops.Canary.products(lagrange, mirrors)

    assert [%{status: :ok}] = Ops.Canary.run(products, lagrange, Path.join(tmp, "canary"))
  end

  @tag subject: "testing/FR-923/stamp"
  test "the canary's stamp names the commit each product resolves to", %{tmp_dir: tmp} do
    {lagrange, _commit} = lagrange(tmp, %{"marker" => "here"})
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: Path.join(tmp, "product"))
    head = at_origin_main(lagrange)

    assert Ops.Canary.stamp(lagrange) == "#{head}..#{head};fixture=#{String.trim(sha)}"
    assert %{inputs: inputs} = Enum.find(Ops.Gates.list(:prepush), &(&1.name == "canary"))
    assert is_function(inputs, 0)
  end

  @tag scenario: "testing/FR-923/S3"
  test "the canary runs a product's precommit whole, so an empty diff scopes nothing out", %{
    tmp_dir: tmp
  } do
    {lagrange, _commit} = lagrange(tmp, %{"marker" => "here"}, @recording_precommit)
    dir = Path.join(tmp, "canary")

    assert [%{status: :ok}] = Ops.Canary.run(Ops.Canary.products(lagrange), lagrange, dir)
    assert File.read!(Path.join(dir, "fixture/precommit.args")) == ~s(["--all"])
  end

  @tag subject: "testing/FR-295/canary-syncs-skills"
  test "the canary syncs a product's skills before its precommit, as an upgrade does", %{
    tmp_dir: tmp
  } do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"}, @skills_precommit)
    results = Ops.Canary.run(Ops.Canary.products(lagrange), lagrange, Path.join(tmp, "canary"))

    assert Enum.map(results, &Ops.Canary.line/1) == ["ok fixture test (lagrange #{commit})"]
  end

  @tag subject: "testing/FR-295/canary-off"
  test "LAGRANGE_CANARY=0 skips the step and says so" do
    assert Ops.Canary.report("unused", "0") == {:skipped, "LAGRANGE_CANARY=0"}
  end

  @tag subject: "testing/FR-295/canary-waits-for-package-surface"
  test "the canary's clones never change under package_surface" do
    steps = Ops.Gates.list(:prepush)
    canary = Enum.find(steps, &(&1.name == "canary"))

    assert Enum.any?(steps, &(&1.name == "package_surface"))
    assert "package_surface" in canary.after
  end

  @tag subject: "testing/FR-295/S2"
  test "a product that builds prints one ok line", %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"})
    results = Ops.Canary.run(Ops.Canary.products(lagrange), lagrange, Path.join(tmp, "canary"))

    assert Enum.map(results, &Ops.Canary.line/1) == ["ok fixture test (lagrange #{commit})"]

    assert [%{"status" => "ok", "product" => "fixture"}] =
             results |> JSON.encode!() |> JSON.decode!()
  end

  @tag scenario: "testing/FR-295/S5"
  test "with no blocking product the step builds nothing and says the products run after the push",
       %{tmp_dir: tmp} do
    {lagrange, _commit} = lagrange(tmp, Map.put(@hook, "marker", "here"), @failing_suite)

    assert Ops.Canary.report(lagrange, nil) == :ok

    assert_received {:mix_shell, :info,
                     ["canary: no blocking product, the rest run after the push"]}

    refute File.exists?(Path.join(lagrange, "tmp/canary/fixture"))
    head = at_origin_main(lagrange)
    assert Ops.Canary.stamp(lagrange) == "#{head}..#{head};"
  end

  # Points `origin/main` at the checkout's head and returns it, the base of a pushed range.
  defp at_origin_main(lagrange) do
    {_, 0} = System.cmd("git", ["update-ref", "refs/remotes/origin/main", "HEAD"], cd: lagrange)
    {head, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: lagrange)
    String.trim(head)
  end

  @tag subject: "testing/FR-295/S5"
  test "while the pre-push hook starts no run after the push, the step builds every product",
       %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"}, @failing_suite)

    assert {:warned, "fail fixture precommit: openspec.ash.sync, test (lagrange " <> rest} =
             Ops.Canary.report(lagrange, nil)

    assert rest == commit <> ")"
  end

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  # A fixture Lagrange checkout whose pre-push hook starts the run after the
  # push, with a bare `origin` whose `main` is the checkout's head.
  defp pushed(tmp, files, mix) do
    {lagrange, commit} = lagrange(tmp, Map.merge(@hook, files), mix)
    origin = Path.join(tmp, "origin.git")
    git!(tmp, ["init", "--quiet", "--bare", origin])
    git!(lagrange, ["remote", "add", "origin", origin])
    git!(lagrange, ["push", "--quiet", "origin", "main"])
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: lagrange)
    {lagrange, commit, String.trim(sha)}
  end

  defp at_once(_label, fun), do: fun.()

  defp ledger_rows(lagrange) do
    lagrange
    |> Path.join(".git/gatehouse/ledger.tsv")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split(&1, "\t"))
  end

  @tag scenario: "testing/FR-295/S1"
  test "after the push lands, a product the commit breaks is reported with its step and the commit",
       %{tmp_dir: tmp} do
    {lagrange, commit, sha} = pushed(tmp, %{}, @mix)

    assert {:warned, "fail fixture compile (lagrange " <> rest} =
             Ops.Canary.after_push(lagrange, sha, hold: &at_once/2)

    assert rest == commit <> ")"
    assert_received {:mix_shell, :info, ["canary: fail fixture compile (lagrange " <> _]}
    assert {out, 0} = System.cmd("git", ["ls-remote", "origin", "refs/heads/main"], cd: lagrange)
    assert out =~ sha
  end

  @tag scenario: "testing/FR-295/S2"
  test "after the push lands, healthy products print one ok line each", %{tmp_dir: tmp} do
    {lagrange, commit, sha} = pushed(tmp, %{"marker" => "here"}, @mix)

    assert Ops.Canary.after_push(lagrange, sha, hold: &at_once/2) == :ok
    assert_received {:mix_shell, :info, ["canary: ok fixture test (lagrange " <> rest]}
    assert rest == commit <> ")"
    assert [[_time, "canary", "canary", "ok", _seconds, ^commit]] = ledger_rows(lagrange)
  end

  @tag scenario: "testing/FR-295/S3"
  test "after the push lands, a failed precommit and a failed suite are both named with their tails",
       %{tmp_dir: tmp} do
    {lagrange, commit, sha} = pushed(tmp, %{"marker" => "here"}, @failing_suite)

    assert Ops.Canary.after_push(lagrange, sha, hold: &at_once/2) ==
             {:warned, "fail fixture precommit: openspec.ash.sync, test (lagrange #{commit})"}

    assert_received {:mix_shell, :info, ["canary: fail fixture " <> report]}
    assert report =~ "precommit: openspec.ash.sync:\n"
    assert report =~ "1 test, 1 failure: Fixture.SessionTest"
  end

  @tag scenario: "testing/FR-923/S1"
  test "a product's precommit failing after the push writes a warned canary row naming the step",
       %{tmp_dir: tmp} do
    {lagrange, commit, sha} = pushed(tmp, %{"marker" => "here"}, @failing_precommit)

    assert {:warned, _} = Ops.Canary.after_push(lagrange, sha, hold: &at_once/2)

    assert [[_time, "canary", "canary", "warned", _seconds, ^commit, found]] =
             ledger_rows(lagrange)

    assert found == "fail fixture precommit: openspec.ash.sync (lagrange #{commit})"
  end

  @tag scenario: "testing/FR-295/S6"
  test "the run waits for the remote's main to become the pushed commit, then builds",
       %{tmp_dir: tmp} do
    {lagrange, _commit, _sha} = pushed(tmp, %{"marker" => "here"}, @mix)
    File.write!(Path.join(lagrange, "later"), "")
    git!(lagrange, ["add", "-A"])
    git!(lagrange, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "later"])
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: lagrange)
    sha = String.trim(sha)

    test = self()

    hold = fn _label, fun ->
      send(test, :landed)
      fun.()
    end

    run = Task.async(fn -> Ops.Canary.after_push(lagrange, sha, every_ms: 50, hold: hold) end)

    refute_receive :landed, 500
    refute File.exists?(Path.join(lagrange, "tmp/canary/fixture"))
    git!(lagrange, ["push", "--quiet", "origin", "main"])

    assert_receive :landed, 30_000
    assert Task.await(run, :infinity) == :ok
    assert File.exists?(Path.join(lagrange, "tmp/canary/fixture"))
  end

  @tag subject: "testing/FR-295/S6"
  test "a push that never lands builds nothing and says so", %{tmp_dir: tmp} do
    {lagrange, _commit, _sha} = pushed(tmp, %{"marker" => "here"}, @mix)
    File.write!(Path.join(lagrange, "later"), "")
    git!(lagrange, ["add", "-A"])
    git!(lagrange, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "later"])
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: lagrange)
    sha = String.trim(sha)

    assert Ops.Canary.after_push(lagrange, sha, wait_ms: 200, every_ms: 50, hold: &at_once/2) ==
             :not_landed

    assert_received {:mix_shell, :info, ["canary: " <> said]}
    assert said == "#{sha} did not land, nothing run"
    refute File.exists?(Path.join(lagrange, "tmp/canary"))
    refute File.exists?(Path.join(lagrange, ".git/gatehouse/ledger.tsv"))
  end

  @tag scenario: "testing/FR-295/S7"
  test "a push gate in another worktree prints the last landed commit's failed canary first",
       %{tmp_dir: tmp} do
    {lagrange, commit, sha} = pushed(tmp, %{"marker" => "here"}, @failing_precommit)
    other = Path.join(tmp, "other")
    git!(lagrange, ["worktree", "add", "--quiet", "--detach", other])

    Ops.Canary.print_last(other)
    refute_received {:mix_shell, :info, _}

    assert {:warned, _} = Ops.Canary.after_push(lagrange, sha, hold: &at_once/2)
    flush_shell()
    Ops.Canary.print_last(other)

    assert_received {:mix_shell, :info, ["canary after the push: warned at " <> line]}
    assert line =~ ~r/^#{commit} \(\S+\): fail fixture precommit: openspec\.ash\.sync /
    assert line =~ "(lagrange #{commit})"
  end

  defp flush_shell do
    receive do
      {:mix_shell, _, _} -> flush_shell()
    after
      0 -> :ok
    end
  end

  @in_repo_mix """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [
        app: :fixture,
        version: "0.0.0",
        aliases: [precommit: &record/1, test: ["compile"]]
      ]

    defp record(_args), do: File.write!("gatehouse.path", System.fetch_env!("GATEHOUSE_PATH"))
  end
  """

  # A fixture Lagrange checkout that holds its product under `example/`.
  defp in_repo(tmp) do
    lagrange = Path.join(tmp, "lagrange")

    commit =
      repo(lagrange, %{
        "marker" => "here",
        "example/mix.exs" => @in_repo_mix,
        "example/lib/fixture.ex" => @lib,
        "example/stale.txt" => "",
        "example/.gitignore" => "/_build/\n/deps/\n",
        "packages/gatehouse_openspec/mix.exs" => "defmodule G.MixProject, do: nil\n",
        "ops/canary.exs" => inspect(%{fixture: [path: "example"]}),
        ".gitignore" => "/tmp/\n"
      })

    {lagrange, commit}
  end

  defp commit_all!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", message])
  end

  @tag scenario: "testing/FR-1176/S1"
  test "a product declared by a path in the checkout is built from the commit under test, with no clone",
       %{tmp_dir: tmp} do
    {lagrange, commit} = in_repo(tmp)
    File.write!(Path.join(lagrange, "example/uncommitted.txt"), "")
    dir = Path.join(tmp, "canary")
    checkout = Path.join(dir, "fixture")

    assert [%{status: :ok} = result] =
             Ops.Canary.run(Ops.Canary.products(lagrange, nil), lagrange, dir)

    assert Ops.Canary.line(result) == "ok fixture test (lagrange #{commit})"
    assert File.read!(Path.join(checkout, "gatehouse.path")) == Path.join(lagrange, "packages")
    refute File.exists?(Path.join(checkout, "uncommitted.txt"))
    assert {top, 0} = System.cmd("git", ["rev-parse", "--show-toplevel"], cd: checkout)
    assert String.trim(top) == checkout

    File.rm!(Path.join(lagrange, "example/stale.txt"))
    commit_all!(lagrange, "drop stale")

    assert [%{status: :ok}] = Ops.Canary.run(Ops.Canary.products(lagrange, nil), lagrange, dir)
    refute File.exists?(Path.join(checkout, "stale.txt"))
    assert File.dir?(Path.join(checkout, "_build"))
  end

  @tag scenario: "testing/FR-1176/S2"
  test "an in-repo product's stamp is its tree at the commit, so a change to it reruns the step",
       %{tmp_dir: tmp} do
    {lagrange, _commit} = in_repo(tmp)
    {tree, 0} = System.cmd("git", ["rev-parse", "HEAD:example"], cd: lagrange)
    head = at_origin_main(lagrange)

    assert Ops.Canary.stamp(lagrange) == "#{head}..#{head};fixture=#{String.trim(tree)}"

    File.write!(Path.join(lagrange, "example/added.txt"), "")
    commit_all!(lagrange, "change the product")

    refute Ops.Canary.stamp(lagrange) =~ ";fixture=#{String.trim(tree)}"
    assert Ops.Canary.stamp(lagrange) =~ ~r/;fixture=[0-9a-f]{40}$/
  end

  @tag scenario: "testing/FR-1176/S3"
  test "a push that removes a package an in-repo product names is refused", %{tmp_dir: tmp} do
    {lagrange, _commit} = in_repo(tmp)

    naming =
      String.replace(
        @in_repo_mix,
        "aliases:",
        ~s(deps: [{:gatehouse_openspec, path: "../packages/gatehouse_openspec"}],\n        aliases:)
      )

    File.write!(Path.join(lagrange, "example/mix.exs"), naming)
    commit_all!(lagrange, "name the package")
    git!(lagrange, ["update-ref", "refs/remotes/origin/main", "HEAD"])
    File.rm_rf!(Path.join(lagrange, "packages/gatehouse_openspec"))
    commit_all!(lagrange, "remove the package")

    assert {:error, refusal} = Ops.Canary.removed(lagrange, Path.join(tmp, "canary"))
    assert refusal =~ ~r/fixture mix\.exs:\d+ names gatehouse_openspec/
  end

  @tag scenario: "testing/FR-1176/S4"
  test "the canary file builds the in-repo example product, blocking, against the tree" do
    root = Ops.Gates.root()

    assert %{example: source} = Ops.Canary.products(root, nil)
    assert source[:blocking] == true
    mix = Path.join([root, source[:path], "mix.exs"])
    assert File.read!(mix) =~ ~s/System.get_env("GATEHOUSE_PATH")/
  end
end
