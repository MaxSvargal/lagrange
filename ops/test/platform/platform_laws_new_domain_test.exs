defmodule Ops.Platform.PlatformLawsNewDomainTest do
  @moduledoc """
  `testing/FR-1636/S3`: a package whose `ash_domains` gains a second domain with one resource has
  derived examples of that resource run with no test file changed; its access matrix fails asking
  for the rows to pin, the only red of the run. The fixture package is a copy of
  `lagrange_billing` in the test's tmp dir; the second domain's sources are
  `ops/test/support/platform_laws_fixture`.
  """
  # protects: testing/FR-1636
  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 1_800_000

  @root Path.expand("../../..", __DIR__)
  @fixture Path.join(@root, "ops/test/support/platform_laws_fixture")
  @second "PlatformLawsFixture.Second"

  defp mix(dir, args) do
    # A gate lane's selection and gate are its own; the child is a whole product run,
    # with a partition of its own so its database is not the parent's.
    System.cmd("mix", args,
      cd: dir,
      env:
        Gatehouse.Tests.ChildEnv.env([
          {"MIX_ENV", "test"},
          {"MIX_DEPS_PATH", Path.join(@root, "deps")},
          {"MIX_BUILD_PATH", nil},
          {"MIX_TEST_PARTITION", "platform-laws-#{System.unique_integer([:positive])}"}
        ]),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "testing/FR-1636/S3"
  test "a second domain in ash_domains gets derived examples with no test file edit", %{
    tmp_dir: tmp
  } do
    package = copy_tree(tmp)
    tests = Path.join(package, "test")
    before = checksums(tests)

    {output, _status} = mix(package, ["test", "--force", "--trace"])

    # The new domain's access cells have no pinned row yet, so its matrix test fails naming
    # the rows to write (`verification/FR-1234`); every other test of the run passes.
    failed = Regex.scan(~r/^\s+\d+\) test (\S+) \(/m, output, capture: :all_but_first)
    assert failed == [["#{@second}.Note/matrix"]], tail(output)

    assert output =~ "#{@second}.Note.create as :member in :active, cell member, active: no row",
           tail(output)

    assert output =~ "Lagrange.Examples.Matrix.#{@second}", tail(output)
    assert output =~ "Lagrange.Examples.Domain.#{@second}", tail(output)
    assert checksums(tests) == before
  end

  @tag scenario: "testing/FR-1636/S3"
  test "the same fixture with derived: false in its config runs no example of either domain", %{
    tmp_dir: tmp
  } do
    package = copy_tree(tmp)
    config = Path.join(package, "config/test.exs")

    File.write!(
      config,
      File.read!(config) <> "\nconfig :lagrange_test_kit, LagrangeTestKit, derived: false\n"
    )

    {output, status} = mix(package, ["test", "--force", "--trace"])

    assert status == 0, tail(output)
    refute output =~ "LagrangeTestKit.Mounted", tail(output)
  end

  defp checksums(dir) do
    for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
        File.regular?(path),
        into: %{} do
      {Path.relative_to(path, dir), :erlang.md5(File.read!(path))}
    end
  end

  # A tree whose `packages/lagrange_billing` is a copy gaining a second domain.
  defp copy_tree(tmp) do
    File.rm_rf!(tmp)
    packages = Path.join(tmp, "packages")
    File.mkdir_p!(packages)
    File.ln_s!(Path.join(@root, "mix.lock"), Path.join(tmp, "mix.lock"))

    for name <- File.ls!(Path.join(@root, "packages")), name != "lagrange_billing" do
      File.ln_s!(Path.join([@root, "packages", name]), Path.join(packages, name))
    end

    copy = Path.join(packages, "lagrange_billing")
    File.cp_r!(Path.join(@root, "packages/lagrange_billing"), copy)

    mix = Path.join(copy, "mix.exs")

    File.write!(
      mix,
      mix
      |> File.read!()
      |> String.replace("path: \"../../packages/", "path: \"#{@root}/packages/")
      |> String.replace("path: \"../", "path: \"#{@root}/packages/")
      |> String.replace(
        "ash_domains: [Lagrange.Billing],",
        "ash_domains: [Lagrange.Billing, #{@second}],"
      )
    )

    File.mkdir_p!(Path.join(copy, "lib/platform_laws_fixture"))

    File.cp!(
      Path.join(@fixture, "second_domain.ex.fixture"),
      Path.join(copy, "lib/platform_laws_fixture/second_domain.ex")
    )

    File.cp!(
      Path.join(@fixture, "second_note.ex.fixture"),
      Path.join(copy, "lib/platform_laws_fixture/second_note.ex")
    )

    for link <- Path.wildcard(Path.join(copy, "_build/*/lib/*/*")),
        {:ok, target} <- [File.read_link(link)],
        Path.type(target) == :relative do
      original =
        link
        |> Path.relative_to(copy)
        |> then(&Path.join(@root, "packages/lagrange_billing/#{&1}"))

      File.rm!(link)
      File.ln_s!(Path.expand(target, Path.dirname(original)), link)
    end

    config = Path.join(copy, "config/test.exs")

    File.write!(
      config,
      config
      |> File.read!()
      |> String.replace("__DIR__", ~s|"#{@root}/packages/lagrange_billing/config"|)
    )

    copy
  end

  defp tail(output), do: output |> String.split("\n") |> Enum.take(-40) |> Enum.join("\n")
end
