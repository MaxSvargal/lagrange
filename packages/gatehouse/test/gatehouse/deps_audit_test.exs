defmodule Gatehouse.DepsAuditTest do
  use ExUnit.Case, async: true

  alias Gatehouse.DepsAudit

  @hex_clean {"No retired or security advisory packages found\n", 0}

  defp audit(vulnerabilities) do
    json =
      JSON.encode!(%{
        "pass" => vulnerabilities == [],
        "vulnerabilities" =>
          for vulnerability <- vulnerabilities,
              {package, version, id, patched, lockfile} = in_lock(vulnerability) do
            %{
              "dependency" => %{
                "package" => package,
                "version" => version,
                "lockfile" => lockfile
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

  defp in_lock({package, version, id, patched}), do: {package, version, id, patched, "mix.lock"}
  defp in_lock(vulnerability), do: vulnerability

  @prewarm "docker/sandbox-prewarm/mix.lock"
  @prewarm_writer "`mix lagrange_gen.prewarm.lock --write --update ecto`"

  @tag subject: ["testing/FR-941/S1", "testing/FR-938/S1"]
  test "an advisory only in the prebuilt lock is reported naming the lock, package and writer" do
    report =
      DepsAudit.report(
        @hex_clean,
        audit([{"ecto", "3.14.2", "GHSA-ecto-ecto-ecto", ["3.14.3"], @prewarm}]),
        "",
        ["ecto"]
      )

    assert [failing] = report.advisories
    assert failing =~ "#{@prewarm}: ecto 3.14.2: GHSA-ecto-ecto-ecto"
    assert failing =~ "patched in 3.14.3; #{@prewarm_writer} clears it"
    refute failing =~ "mix deps.update"
  end

  @tag subject: "testing/FR-941/S2"
  test "one advisory in three locks is named once per lock, each with its own writer" do
    found =
      for lock <- ["mix.lock", "apps/shop/mix.lock", @prewarm],
          do: {"ecto", "3.14.2", "GHSA-ecto-ecto-ecto", ["3.14.3"], lock}

    report = DepsAudit.report(@hex_clean, audit(found), "", ["ecto"])

    assert [root, app, prewarm] = report.advisories
    assert root =~ ~r/^mix.lock: ecto .*`mix deps.update ecto` clears it/
    assert app =~ ~r/^apps\/shop\/mix.lock: ecto .*`mix deps.update ecto` in apps\/shop clears/

    assert prewarm =~
             ~r/^docker\/sandbox-prewarm\/mix.lock: ecto .*#{Regex.escape(@prewarm_writer)}/
  end

  @tag subject: "Gatehouse.DepsAudit.report/5/configured-writer"
  test "a writer row the project configures names the fix for its lock" do
    report =
      DepsAudit.report(
        @hex_clean,
        audit([{"ecto", "3.14.2", "GHSA-ecto-ecto-ecto", ["3.14.3"], "priv/template/mix.lock"}]),
        "",
        ["ecto"],
        [{"priv/template/mix.lock", "mix template.lock --update"}]
      )

    assert [failing] = report.advisories
    assert failing =~ "`mix template.lock --update ecto` clears it"
  end

  @tag subject: "testing/FR-297/S1"
  test "a locked package with an advisory not on the accepted list is reported naming both" do
    report =
      DepsAudit.report(
        @hex_clean,
        audit([{"plug", "1.15.0", "GHSA-new1-new1-new1", ["1.15.3"]}]),
        "GHSA-gone-gone-gone plug kept for the old parser\n",
        ["plug"]
      )

    assert [failing] = report.advisories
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

    assert report == %{failing: [], advisories: [], reported: [], accepted: 2}
  end

  @tag subject: "Gatehouse.DepsAudit.report/4/reports-unchecked-feeds"
  test "an unreachable feed is reported, a retired package is an advisory, a reasonless row fails" do
    report =
      DepsAudit.report(
        {"Retired:\n  decimal 1.0.0 (security)\nFound retired packages\n", 1},
        {"** (MixAudit) could not clone the advisories repository\n", 1},
        "GHSA-bbbb-bbbb-bbbb plug\n",
        ["plug", "decimal"]
      )

    assert [reasonless] = report.failing
    assert [retired] = report.advisories
    assert reasonless =~ "deps.accepted:1: GHSA-bbbb-bbbb-bbbb needs a package and a reason"
    assert retired =~ "Found retired packages"
    assert ["advisory feed unavailable, advisories unchecked: " <> _] = report.reported
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.DepsAudit.lockfiles/1/tracked-only"
  test "a lockfile a test left untracked or ignored under tmp/ is not audited", %{tmp_dir: root} do
    git! = fn args -> {_, 0} = System.cmd("git", args, cd: root) end
    vulnerable = ~s(%{"bandit": {:hex, :bandit, "1.5.7", "x", [:mix], [], "hexpm", "y"}}\n)

    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    File.write!(Path.join(root, "mix.exs"), "")
    File.write!(Path.join(root, ".gitignore"), "/apps/a/tmp/ignored/\n")

    for dir <- ["apps/a/tmp/ignored", "apps/a/tmp/untracked"] do
      File.mkdir_p!(Path.join(root, dir))
      File.write!(Path.join([root, dir, "mix.lock"]), vulnerable)
      File.write!(Path.join([root, dir, "mix.exs"]), "")
    end

    git!.(["init", "-b", "main", "-q"])
    git!.(["add", "mix.lock", ".gitignore"])

    assert DepsAudit.lockfiles(root) == ["mix.lock"]

    git!.(["add", "-f", "apps/a/tmp/untracked/mix.lock"])
    assert DepsAudit.lockfiles(root) == ["apps/a/tmp/untracked/mix.lock", "mix.lock"]
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.DepsAudit.lockfiles/1/every-project-lock"
  test "every tracked lock with a mix.exs beside it is audited, a template's included", %{
    tmp_dir: root
  } do
    git! = fn args -> {_, 0} = System.cmd("git", args, cd: root) end

    for dir <- [".", "apps/shop", "packages/kit", "docker/sandbox-prewarm", "notes"] do
      File.mkdir_p!(Path.join(root, dir))
      File.write!(Path.join([root, dir, "mix.lock"]), "%{}\n")
      if dir != "notes", do: File.write!(Path.join([root, dir, "mix.exs"]), "")
    end

    git!.(["init", "-b", "main", "-q"])
    git!.(["add", "-A"])

    assert DepsAudit.lockfiles(root) == [
             "apps/shop/mix.lock",
             "docker/sandbox-prewarm/mix.lock",
             "mix.lock",
             "packages/kit/mix.lock"
           ]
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
