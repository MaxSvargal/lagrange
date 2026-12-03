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

  # What a host reports for every product of the canary file, as `Ops.Canary.report_products/2`.
  defp built(lagrange),
    do: Ops.Canary.report_products(lagrange, Ops.Canary.products(lagrange))

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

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

    range(
      tmp,
      %{
        "#{package}/mix.exs" => "defmodule G.MixProject, do: nil\n",
        "#{package}/lib/g.ex" => "defmodule G, do: nil\n",
        "#{package}/CHANGELOG.md" => @changelog
      },
      %{
        "#{package}/lib/g.ex" => "defmodule G, do: def(g, do: 1)\n",
        "#{package}/CHANGELOG.md" =>
          String.replace(@changelog, "#{heading}\n\n", "#{heading}\n\n#{entry}\n")
      }
    )
  end

  # A range on top of `origin/main` holding `files` that writes `changes`, with a failing product.
  defp range(tmp, files, changes) do
    {lagrange, _} = lagrange(tmp, Map.put(files, "marker", "here"), @failing_precommit)
    {_, 0} = System.cmd("git", ["update-ref", "refs/remotes/origin/main", "HEAD"], cd: lagrange)

    for {path, text} <- changes do
      File.mkdir_p!(Path.dirname(Path.join(lagrange, path)))
      File.write!(Path.join(lagrange, path), text)
    end

    for args <- [
          ["add", "-A"],
          ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "g"]
        ],
        do: {_, 0} = System.cmd("git", args, cd: lagrange, stderr_to_stdout: true)

    lagrange
  end

  # A package `p` with `mix` as its project file, a CHANGELOG with an empty Breaking section,
  # and `extra` files.
  defp package_p(mix, extra) do
    Map.merge(
      %{
        "packages/p/mix.exs" => mix,
        "packages/p/lib/p.ex" => "defmodule P, do: nil\n",
        "packages/p/CHANGELOG.md" => @changelog
      },
      extra
    )
  end

  @plain_package "defmodule P.MixProject do\n  use Mix.Project\n  def project, do: [app: :p]\nend\n"

  @tag scenario: "testing/FR-1066/S1"
  test "a range changing only a package's config names it as missing a Breaking entry",
       %{tmp_dir: tmp} do
    lagrange =
      range(
        tmp,
        package_p(@plain_package, %{"packages/p/config/config.exs" => "import Config\n"}),
        %{
          "packages/p/config/config.exs" => "import Config\nconfig :p, on: true\n"
        }
      )

    assert {:warned, warning} = Ops.Canary.report(lagrange)
    assert warning =~ "no Breaking entry: p"
  end

  @tag scenario: "testing/FR-1066/S2"
  test "a range changing only an asset the package declares under files names it",
       %{tmp_dir: tmp} do
    mix = """
    defmodule P.MixProject do
      use Mix.Project

      def project,
        do: [app: :p, package: [licenses: ["MIT"], files: ~w(lib assets mix.exs README.md CHANGELOG.md)]]
    end
    """

    lagrange =
      range(tmp, package_p(mix, %{"packages/p/assets/app.css" => "a {}\n"}), %{
        "packages/p/assets/app.css" => "a { color: red }\n"
      })

    assert {:warned, warning} = Ops.Canary.report(lagrange)
    assert warning =~ "no Breaking entry: p"
  end

  @tag scenario: "testing/FR-1066/S3"
  test "a range changing only a package's tests names no missing entry for it",
       %{tmp_dir: tmp} do
    lagrange =
      range(tmp, package_p(@plain_package, %{"packages/p/test/p_test.exs" => "# t\n"}), %{
        "packages/p/test/p_test.exs" => "# t2\n",
        "packages/p/README.md" => "# P\n"
      })

    assert {:warned, warning} = Ops.Canary.report(lagrange)
    assert warning =~ "fail fixture precommit: openspec.ash.sync"
    refute warning =~ "Breaking"
  end

  @tag scenario: "testing/FR-1044/S1"
  test "a failing product names a changed package whose CHANGELOG gained no Breaking line",
       %{tmp_dir: tmp} do
    lagrange = breaking_range(tmp, "### Changes", "- `G.g/0` now returns 1.")

    assert {:warned, warning} = built(lagrange)
    assert warning =~ "fail fixture precommit: openspec.ash.sync"
    assert warning =~ "no Breaking entry: gatehouse_openspec"
  end

  @tag scenario: "testing/FR-1044/S2"
  test "a failing product with the Breaking entry present is reported as before",
       %{tmp_dir: tmp} do
    lagrange = breaking_range(tmp, "### Breaking", "- `G.g/0` now returns 1.")

    assert {:warned, warning} = built(lagrange)
    assert warning =~ "fail fixture precommit: openspec.ash.sync"
    refute warning =~ "Breaking"
  end

  # Clones `product` into the canary's checkout of `name` with an
  # `uploadpack` that logs each fetch from the product's remote to `log`.
  defp counted_checkout(lagrange, name, product, log) do
    checkout = Path.join([lagrange, "tmp/canary", name])
    File.mkdir_p!(Path.dirname(checkout))
    git!(lagrange, ["clone", "--quiet", "--no-checkout", product, checkout])
    counter = Path.join(Path.dirname(log), "upload-pack-#{name}")
    File.write!(counter, "#!/bin/sh\necho #{name} >> '#{log}'\nexec git upload-pack \"$@\"\n")
    File.chmod!(counter, 0o755)
    git!(checkout, ["config", "remote.origin.uploadpack", counter])
  end

  defp fetches(log, name),
    do: log |> File.read!() |> String.split("\n", trim: true) |> Enum.count(&(&1 == name))

  @tag scenario: "testing/FR-1065/S1"
  test "a push that removes a package fetches each product once, and the next run fetches anew",
       %{tmp_dir: tmp} do
    lagrange = Path.join(tmp, "lagrange")
    log = Path.join(tmp, "fetches.log")
    File.write!(log, "")

    for name <- ["one", "two"] do
      repo(Path.join(tmp, name), %{
        "mix.exs" => @mix,
        "lib/fixture.ex" => @lib,
        ".gitignore" => "/_build/\n"
      })
    end

    canary =
      inspect(%{
        one: [git: Path.join(tmp, "one"), ref: "main", blocking: true],
        two: [git: Path.join(tmp, "two"), ref: "main", blocking: true]
      })

    repo(lagrange, %{
      "marker" => "here",
      "ops/canary.exs" => canary,
      "packages/gone/mix.exs" => "defmodule Gone.MixProject, do: nil\n",
      ".gitignore" => "/tmp/\n"
    })

    at_origin_main(lagrange)
    File.rm_rf!(Path.join(lagrange, "packages/gone"))
    commit_all!(lagrange, "remove the package")

    for name <- ["one", "two"], do: counted_checkout(lagrange, name, Path.join(tmp, name), log)

    assert Ops.Canary.report(lagrange, nil) == :ok
    assert fetches(log, "one") == 1
    assert fetches(log, "two") == 1

    File.write!(Path.join([tmp, "one", "moved.txt"]), "")
    commit_all!(Path.join(tmp, "one"), "move main")
    {moved, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: Path.join(tmp, "one"))

    assert Ops.Canary.report(lagrange, nil) == :ok
    assert fetches(log, "one") == 2

    assert {^moved, 0} =
             System.cmd("git", ["rev-parse", "HEAD"], cd: Path.join(lagrange, "tmp/canary/one"))
  end

  @tag scenario: "testing/FR-295/S1"
  test "a product the checkout breaks is reported with its failing step and the commit, and the step passes",
       %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{})

    assert {:warned, "fail fixture compile (lagrange " <> _} = built(lagrange)
    assert_received {:mix_shell, :info, [report]}
    assert report =~ "canary: fail fixture compile (lagrange #{commit})"
    assert report =~ "marker"
  end

  @tag scenario: "testing/FR-923/S1"
  test "a product whose precommit fails warns and names the product's failed step", %{
    tmp_dir: tmp
  } do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"}, @failing_precommit)

    assert built(lagrange) ==
             {:warned, "fail fixture precommit: openspec.ash.sync (lagrange #{commit})"}
  end

  @tag scenario: "testing/FR-295/S3"
  test "a product's suite runs and is reported when its precommit fails", %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"}, @failing_suite)

    assert {:warned, warned} = built(lagrange)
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
    files = %{"marker" => "here"}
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
             built(lagrange)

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
    {lagrange, _commit} = lagrange(tmp, %{"marker" => "here"}, @mix, blocking: true)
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

  @tag scenario: "testing/FR-295/S2"
  test "a product that builds prints one ok line", %{tmp_dir: tmp} do
    {lagrange, commit} = lagrange(tmp, %{"marker" => "here"})
    results = Ops.Canary.run(Ops.Canary.products(lagrange), lagrange, Path.join(tmp, "canary"))

    assert Enum.map(results, &Ops.Canary.line/1) == ["ok fixture test (lagrange #{commit})"]

    assert [%{"status" => "ok", "product" => "fixture"}] =
             results |> JSON.encode!() |> JSON.decode!()
  end

  @tag scenario: "testing/FR-295/S8"
  test "a prepush builds only the blocking products", %{tmp_dir: tmp} do
    lagrange = Path.join(tmp, "lagrange")

    for name <- ["gate", "rest", "more"] do
      repo(Path.join(tmp, name), %{
        "mix.exs" => @mix,
        "lib/fixture.ex" => @lib,
        ".gitignore" => "/_build/\n"
      })
    end

    canary =
      inspect(%{
        gate: [git: Path.join(tmp, "gate"), ref: "main", blocking: true],
        rest: [git: Path.join(tmp, "rest"), ref: "main"],
        more: [git: Path.join(tmp, "more"), ref: "main"]
      })

    repo(lagrange, %{"marker" => "here", "ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"})

    assert Ops.Canary.report(lagrange, nil) == :ok

    assert File.exists?(Path.join(lagrange, "tmp/canary/gate/mix.exs"))
    refute File.exists?(Path.join(lagrange, "tmp/canary/rest"))
    refute File.exists?(Path.join(lagrange, "tmp/canary/more"))
  end

  @tag scenario: "testing/FR-295/S10"
  test "the push gate prints no landed-canary line" do
    Code.ensure_loaded!(Ops.Canary)
    landed = for stem <- ["print_last", "after" <> "_push"], do: String.to_atom(stem)

    refute Enum.any?(Keyword.keys(Ops.Canary.__info__(:functions)), &(&1 in landed))
  end

  # Points `origin/main` at the checkout's head and returns it, the base of a pushed range.
  defp at_origin_main(lagrange) do
    {_, 0} = System.cmd("git", ["update-ref", "refs/remotes/origin/main", "HEAD"], cd: lagrange)
    {head, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: lagrange)
    String.trim(head)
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
        "ops/canary.exs" => inspect(%{fixture: [path: "example", blocking: true]}),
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

  @elsewhere "the operator's prepush canary and the product's own pin bump"

  # A fixture Lagrange checkout whose canary file holds a buildable `fixture` and an
  # `unreachable` whose source cannot be fetched, merged with `extra`.
  defp hosted(tmp, extra \\ %{}) do
    product = Path.join(tmp, "product")
    repo(product, %{"mix.exs" => @mix, "lib/fixture.ex" => @lib, ".gitignore" => "/_build/\n"})
    lagrange = Path.join(tmp, "lagrange")

    canary =
      %{
        fixture: [git: product, ref: "main"],
        unreachable: [git: Path.join(tmp, "no-such-repo"), ref: "main", elsewhere: @elsewhere]
      }
      |> Map.merge(extra)
      |> inspect()

    commit =
      repo(lagrange, %{"marker" => "here", "ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"})

    {lagrange, commit}
  end

  defp built(lagrange, declared),
    do: Ops.Canary.report_products(lagrange, Ops.Canary.products(lagrange, nil, declared))

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1300/S1"
  test "a product the host does not declare is named and never fetched", %{tmp_dir: tmp} do
    {lagrange, _commit} = hosted(tmp)

    built(lagrange, "fixture")
    lines = printed()

    assert "canary: unreachable: not on this host; checked by #{@elsewhere}" in lines
    refute File.exists?(Path.join(lagrange, "tmp/canary/unreachable"))
    refute Enum.any?(lines, &(&1 =~ "fetch"))
  end

  @tag scenario: "testing/FR-1300/S2"
  test "an expected absence leaves the step green", %{tmp_dir: tmp} do
    {lagrange, _commit} = hosted(tmp)

    assert built(lagrange, "fixture") == :ok
  end

  @tag scenario: "testing/FR-1300/S3"
  test "an in-repo product is built though the host lists only a git product", %{tmp_dir: tmp} do
    {lagrange, _commit} = in_repo(tmp)
    products = Ops.Canary.products(lagrange, nil, "reelsberry")

    refute Keyword.has_key?(products.fixture, :here)

    assert %{status: :ok} =
             products
             |> Ops.Canary.run(lagrange, Path.join(tmp, "canary"))
             |> Enum.find(&(&1.product == "fixture"))
  end

  @tag scenario: "testing/FR-1300/S4"
  test "without the variable every product is tried and none is named absent", %{tmp_dir: tmp} do
    {lagrange, _commit} = hosted(tmp)

    assert {:skipped, "skipped unreachable fetch" <> _} = built(lagrange, nil)
    refute Enum.any?(printed(), &(&1 =~ "not on this host"))
    assert File.exists?(Path.join(lagrange, "tmp/canary/fixture/mix.exs"))
  end

  @tag scenario: "testing/FR-1300/S5"
  test "a blocking product the host does not list fails the step, naming it", %{tmp_dir: tmp} do
    {lagrange, _commit} =
      hosted(tmp, %{gate: [git: Path.join(tmp, "product"), ref: "main", blocking: true]})

    assert {:error, message} = built(lagrange, "fixture")
    assert message =~ "gate: not on this host"
    refute File.exists?(Path.join(lagrange, "tmp/canary/gate"))
  end

  @tag scenario: "testing/FR-1301/S1"
  test "a declared product that cannot be fetched warns, naming its source", %{tmp_dir: tmp} do
    {lagrange, _commit} = hosted(tmp)

    assert {:warned, text} = built(lagrange, "fixture,unreachable")
    assert text =~ "unreachable"
    assert text =~ Path.join(tmp, "no-such-repo")
    assert text =~ "declared on this host"
  end

  @tag scenario: "testing/FR-1301/S2"
  test "a declared name the canary file lacks warns, and the others build", %{tmp_dir: tmp} do
    {lagrange, _commit} = hosted(tmp)

    assert {:warned, text} = built(lagrange, "fixture,resher")
    assert text =~ "resher is declared on this host and is not in ops/canary.exs"
    assert File.exists?(Path.join(lagrange, "tmp/canary/fixture/mix.exs"))
  end

  @tag scenario: "testing/FR-1301/S3"
  test "a host that declares nothing keeps the skip for an unfetched product", %{tmp_dir: tmp} do
    {lagrange, _commit} = hosted(tmp)

    assert {:skipped, _} = built(lagrange, nil)
  end
end
