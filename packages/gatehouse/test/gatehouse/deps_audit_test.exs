defmodule Gatehouse.DepsAuditTest do
  use ExUnit.Case, async: true

  alias Gatehouse.DepsAudit

  @hex_clean {"No retired or security advisory packages found\n", 0}

  defp audit(vulnerabilities) do
    json =
      JSON.encode!(%{
        "pass" => vulnerabilities == [],
        "vulnerabilities" =>
          for {package, version, id, patched} <- vulnerabilities do
            %{
              "dependency" => %{
                "package" => package,
                "version" => version,
                "lockfile" => "mix.lock"
              },
              "advisory" => %{
                "id" => id,
                "package" => package,
                "title" => "Infinite loop",
                "description" => "CVE-2026-47066 hangs the parser",
                "first_patched_versions" => patched
              }
            }
          end
      })

    {"==> mix_audit\nCompiling 1 file (.ex)\n" <> json <> "\n", 1}
  end

  @tag subject: "testing/FR-297/S1"
  test "a locked package with an advisory not on the accepted list fails naming both" do
    report =
      DepsAudit.report(
        @hex_clean,
        audit([{"plug", "1.15.0", "GHSA-new1-new1-new1", ["1.15.3"]}]),
        "GHSA-gone-gone-gone plug kept for the old parser\n",
        ["plug"]
      )

    assert [failing] = report.failing
    assert failing =~ "plug 1.15.0: GHSA-new1-new1-new1"
    assert failing =~ "patched in 1.15.3; `mix deps.update plug`"
    assert report.accepted == 0
    assert [stale] = report.reported
    assert stale =~ "deps.accepted:1: GHSA-gone-gone-gone plug matches nothing locked"
  end

  @tag subject: "testing/FR-297/S2"
  test "advisories all on the accepted list pass and count, by id or by CVE" do
    accepted = """
    # advisory package reason
    GHSA-aaaa-aaaa-aaaa plug no request reaches the parser
    CVE-2026-47066 hackney only a trusted origin is called
    retired hackney kept until the client moves to req
    """

    report =
      DepsAudit.report(
        @hex_clean,
        audit([
          {"plug", "1.15.0", "GHSA-aaaa-aaaa-aaaa", []},
          {"hackney", "1.20.1", "GHSA-6cp8-v795-jr2j", ["1.25.0"]}
        ]),
        accepted,
        ["plug", "hackney"]
      )

    assert report == %{failing: [], reported: [], accepted: 2}
  end

  @tag subject: "Gatehouse.DepsAudit.report/4/reports-unchecked-feeds"
  test "an unreachable feed is reported, a retired package fails, a reasonless row fails" do
    report =
      DepsAudit.report(
        {"Retired:\n  decimal 1.0.0 (security)\nFound retired packages\n", 1},
        {"** (MixAudit) could not clone the advisories repository\n", 1},
        "GHSA-bbbb-bbbb-bbbb plug\n",
        ["plug", "decimal"]
      )

    assert [reasonless, retired] = report.failing
    assert reasonless =~ "deps.accepted:1: GHSA-bbbb-bbbb-bbbb needs a package and a reason"
    assert retired =~ "Found retired packages"
    assert ["advisory feed unavailable, advisories unchecked: " <> _] = report.reported
  end

  @tag :tmp_dir
  @tag subject: "Gatehouse.DepsAudit.lockfiles/1/tracked-only"
  test "a lockfile a test left untracked or ignored under tmp/ is not audited", %{tmp_dir: root} do
    git! = fn args -> {_, 0} = System.cmd("git", args, cd: root) end
    vulnerable = ~s(%{"bandit": {:hex, :bandit, "1.5.7", "x", [:mix], [], "hexpm", "y"}}\n)

    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    File.write!(Path.join(root, ".gitignore"), "/apps/a/tmp/ignored/\n")

    for dir <- ["apps/a/tmp/ignored", "apps/a/tmp/untracked"] do
      File.mkdir_p!(Path.join(root, dir))
      File.write!(Path.join([root, dir, "mix.lock"]), vulnerable)
    end

    git!.(["init", "-q"])
    git!.(["add", "mix.lock", ".gitignore"])

    assert DepsAudit.lockfiles(root) == ["mix.lock"]

    git!.(["add", "-f", "apps/a/tmp/untracked/mix.lock"])
    assert DepsAudit.lockfiles(root) == ["apps/a/tmp/untracked/mix.lock", "mix.lock"]
  end

  @tag subject: "Gatehouse.DepsAudit.report/4/unparsed-report"
  test "a report that does not parse is reported naming the command, with valid text" do
    latin1 =
      ~s({"pass":false,"vulnerabilities":[{"description":"a \\x{2014} b ) <> <<167>> <> ~s("}]})

    report =
      DepsAudit.report(@hex_clean, {"==> mix_audit\n" <> latin1 <> "\n", 1}, "", ["plug"])

    assert report.failing == []
    assert [unparsed] = report.reported
    assert unparsed =~ "`mix deps.audit --format json` printed a report that does not parse"
    assert unparsed =~ "advisories unchecked: {\"pass\":false"
    assert String.valid?(unparsed)
  end
end
