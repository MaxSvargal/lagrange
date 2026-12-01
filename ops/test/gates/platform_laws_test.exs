defmodule Ops.Gates.PlatformLawsTest do
  @moduledoc """
  `testing/FR-1637`: a package with `ash_domains` keeps its domains under the kit's laws; turning the
  derived suites off, or dropping a domain from them, needs a `reason:`.
  """
  # protects: testing/FR-1637
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp package(dir, name, domains, test_config) do
    put(dir, "packages/#{name}/mix.exs", """
    defmodule Fixture.MixProject do
      def application, do: [env: [ash_domains: [#{domains}]]]
    end
    """)

    put(dir, "packages/#{name}/config/test.exs", """
    import Config

    config :logger, level: :warning

    #{test_config}
    """)
  end

  defp findings(dir),
    do: Gatehouse.SourceRules.findings([SourceRules.PlatformLaws], dir, "platform_laws", [])

  @tag scenario: "testing/FR-1637/S1"
  test "suites turned off with no reason are named with the package, domain and line", %{
    tmp_dir: dir
  } do
    package(dir, "fixture", "Fixture.Domain", """
    config :lagrange_test_kit, LagrangeTestKit,
      repos: [Fixture.Repo],
      derived: false
    """)

    assert [%{file: "packages/fixture/config/test.exs", line: 7, message: message} = finding] =
             findings(dir)

    refute Map.get(finding, :report, false)
    assert message =~ "fixture"
    assert message =~ "Fixture.Domain"
  end

  @tag scenario: "testing/FR-1637/S2"
  test "a reason makes it one advisory line that quotes it", %{tmp_dir: dir} do
    package(dir, "fixture", "Fixture.Domain", """
    config :lagrange_test_kit, LagrangeTestKit,
      derived: false,
      reason: "generator fixtures only"
    """)

    assert [%{report: true, message: message}] = findings(dir)
    assert message =~ "generator fixtures only"
    assert message =~ "fixture"
  end

  @tag scenario: "testing/FR-1637/S2"
  test "a reason inside the domains option counts too", %{tmp_dir: dir} do
    package(dir, "fixture", "Fixture.Domain, Fixture.Other", """
    config :lagrange_test_kit, LagrangeTestKit,
      domains: [except: [Fixture.Other], reason: "see the draft"]
    """)

    assert [%{report: true, message: message}] = findings(dir)
    assert message =~ "Fixture.Other"
    assert message =~ "see the draft"
  end

  @tag scenario: "testing/FR-1637/S3"
  test "a package with no domains is not checked", %{tmp_dir: dir} do
    put(dir, "packages/plain/mix.exs", "defmodule Plain.MixProject do\nend\n")

    put(dir, "packages/plain/config/test.exs", """
    import Config
    config :lagrange_test_kit, LagrangeTestKit, derived: false
    """)

    put(dir, "packages/bare/mix.exs", "defmodule Bare.MixProject do\nend\n")

    assert findings(dir) == []
  end

  @tag scenario: "testing/FR-1637/S4"
  test "a dropped domain with no reason is named, the kept one is not", %{tmp_dir: dir} do
    package(dir, "fixture", "Fixture.Domain, Fixture.Other", """
    config :lagrange_test_kit, LagrangeTestKit,
      domains: [except: [Fixture.Other]]
    """)

    assert [%{file: "packages/fixture/config/test.exs", line: 6, message: message} = finding] =
             findings(dir)

    refute Map.get(finding, :report, false)
    assert message =~ "Fixture.Other"
    refute message =~ "Fixture.Domain"
  end

  test "a package that keeps every domain on is clean", %{tmp_dir: dir} do
    package(dir, "fixture", "Fixture.Domain", """
    config :lagrange_test_kit, LagrangeTestKit, repos: [Fixture.Repo]
    """)

    assert findings(dir) == []
  end
end
