defmodule Gatehouse.DepsAuditBaseTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Base, DepsAudit, Events}

  @hex_clean {"No retired or security advisory packages found\n", 0}
  @advisory "EEF-CVE-2026-117678"

  defp audit(vulnerabilities) do
    json =
      JSON.encode!(%{
        "pass" => vulnerabilities == [],
        "vulnerabilities" =>
          for {package, version} <- vulnerabilities do
            %{
              "dependency" => %{
                "package" => package,
                "version" => version,
                "lockfile" => "mix.lock"
              },
              "advisory" => %{
                "id" => @advisory,
                "package" => package,
                "title" => "Super-linear punycode decoding",
                "description" => "CVE-2026-117678",
                "first_patched_versions" => ["6.1.2"]
              }
            }
          end
      })

    {json <> "\n", 1}
  end

  defp lock(rows) do
    body =
      Enum.map_join(rows, "", fn {package, version} ->
        ~s(  "#{package}": {:hex, :#{package}, "#{version}", "x", [:mix], [], "hexpm", "y"},\n)
      end)

    "%{\n" <> body <> "}\n"
  end

  defp repo!(root, base_rows) do
    git!(root, ["init", "-b", "main", "-q"])
    File.write!(Path.join(root, "mix.exs"), "")
    File.write!(Path.join(root, "mix.lock"), lock(base_rows))
    File.write!(Path.join(root, "README.md"), "base\n")
    commit!(root, "base")
    git!(root, ["checkout", "-q", "-b", "lane"])
    root
  end

  defp commit!(root, message) do
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", message])
  end

  defp git!(root, args), do: {_, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp check(root, hex, audit),
    do: Base.with_ref("main", fn -> DepsAudit.check(root, hex, audit) end)

  defp findings(root), do: Events.read(root, kind: "deps_base_finding", with_test: true)

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "testing/FR-1402/S1"
  test "an advisory published after the lane began is a base finding, recorded once", %{
    tmp_dir: root
  } do
    repo!(root, [{"idna", "6.1.1"}, {"jason", "1.4.4"}])
    File.write!(Path.join(root, "README.md"), "lane\n")
    commit!(root, "lane")

    report = check(root, @hex_clean, audit([{"idna", "6.1.1"}]))

    assert report.failing == []
    assert [line] = report.base
    assert line =~ "mix.lock: idna 6.1.1: #{@advisory}"

    assert [event] = findings(root)
    {:ok, fork} = Base.fork(root, "main")

    assert %{"package" => "idna", "advisory" => @advisory, "lock" => "mix.lock", "base" => ^fork} =
             event["data"]

    assert check(root, @hex_clean, audit([{"idna", "6.1.1"}])).failing == []
    assert length(findings(root)) == 1
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "testing/FR-1402/S1"
  test "a lane that changes another row of the same lock keeps the advisory a base finding", %{
    tmp_dir: root
  } do
    repo!(root, [{"idna", "6.1.1"}, {"jason", "1.4.4"}])
    File.write!(Path.join(root, "mix.lock"), lock([{"idna", "6.1.1"}, {"jason", "1.4.5"}]))
    commit!(root, "lane bumps jason")

    report = check(root, @hex_clean, audit([{"idna", "6.1.1"}]))

    assert report.failing == []
    assert [_idna] = report.base
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "testing/FR-1402/S2"
  test "a lane that locks the vulnerable version reports it as an advisory, no base finding", %{
    tmp_dir: root
  } do
    repo!(root, [{"idna", "6.1.2"}, {"jason", "1.4.4"}])
    File.write!(Path.join(root, "mix.lock"), lock([{"idna", "6.1.1"}, {"jason", "1.4.4"}]))
    commit!(root, "lane pins idna back")

    report = check(root, @hex_clean, audit([{"idna", "6.1.1"}]))

    assert [advisory] = report.advisories
    assert advisory =~ "idna 6.1.1: #{@advisory}"
    assert report.base == []
    assert findings(root) == []
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "testing/FR-1402/S2"
  test "the run on the base itself names every finding as an advisory", %{tmp_dir: root} do
    repo!(root, [{"idna", "6.1.1"}])
    git!(root, ["checkout", "-q", "main"])

    report = check(root, @hex_clean, audit([{"idna", "6.1.1"}]))

    assert [advisory] = report.advisories
    assert advisory =~ "idna 6.1.1: #{@advisory}"
    refute Map.has_key?(report, :base)
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "testing/FR-1402/S1"
  test "a package retired in an untouched row is a base finding, one the lane locks an advisory",
       %{
         tmp_dir: root
       } do
    repo!(root, [{"decimal", "1.0.0"}, {"jason", "1.4.4"}])
    File.write!(Path.join(root, "README.md"), "lane\n")
    commit!(root, "lane")

    retired =
      {"Dependency  Version  Retirement reason\ndecimal     1.0.0    (security) use 2.0\nFound retired packages\n",
       1}

    report = check(root, retired, audit([]))

    assert report.failing == []
    assert [line] = report.base
    assert line =~ "mix.lock: decimal 1.0.0: retired"
    assert [%{"data" => %{"advisory" => "retired", "package" => "decimal"}}] = findings(root)

    File.write!(
      Path.join(root, "mix.lock"),
      lock([{"decimal", "1.0.0"}, {"jason", "1.4.5"}, {"plug", "1.0.0"}])
    )

    commit!(root, "lane adds plug")

    retired_plug =
      {"Dependency  Version  Retirement reason\ndecimal     1.0.0    (security) use 2.0\nplug        1.0.0    (invalid)\nFound retired packages\n",
       1}

    report = check(root, retired_plug, audit([]))
    assert report.failing == []
    assert [advisory] = report.advisories
    assert advisory =~ "Found retired packages"
  end
end
