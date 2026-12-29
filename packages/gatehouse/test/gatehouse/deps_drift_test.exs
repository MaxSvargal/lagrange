# protects: testing/FR-1385
defmodule Gatehouse.DepsDriftTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.DepsDrift
  alias Mix.Tasks.Gatehouse.DepsDrift, as: DriftTask

  # Canned outputs only: nothing here runs an audit or reaches hex.
  @hex_clean {"No retired or security advisory packages found\n", 0}
  @locked ["idna", "jason", "mint", "hpax"]
  @advisory "GHSA-idna-idna-idna"

  @up_to_date {"""
               Dependency  Current  Latest  Status
               idna        6.1.1    6.1.1   Up-to-date

               Run `mix hex.outdated APP` to see requirements for a specific dependency.
               """, 0}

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
                "title" => "Unbounded label",
                "description" => "CVE-2026-117678 hangs the encoder",
                "first_patched_versions" => patched
              }
            }
          end
      })

    {"==> mix_audit\n" <> json <> "\n", 1}
  end

  defp audits(audit, opts \\ []) do
    fn _root ->
      %{
        hex: Keyword.get(opts, :hex, @hex_clean),
        audit: audit,
        accepted: Keyword.get(opts, :accepted, ""),
        locked: @locked,
        writers: []
      }
    end
  end

  defp outdated(table, requirements \\ %{}) do
    fn
      [], "/root/." -> table
      [package], "/root/." -> Map.fetch!(requirements, package)
    end
  end

  defp drift(argv, opts) do
    defaults = [root: "/root", projects: ["."], outdated: outdated(@up_to_date)]
    capture_io(fn -> DriftTask.command(argv, Keyword.merge(defaults, opts)) end)
  end

  defp idna_advisory, do: audit([{"idna", "6.1.1", @advisory, ["6.1.2", "7.0.0"]}])

  @tag scenario: "testing/FR-1385/S1"
  test "an unaccepted advisory is a candidate with its lock, versions and id" do
    out = drift(["--json"], audits: audits(idna_advisory()))

    assert [candidate] = JSON.decode!(out)

    assert %{
             "kind" => "advisory",
             "package" => "idna",
             "lockfile" => "mix.lock",
             "version" => "6.1.1",
             "target" => "6.1.2",
             "advisory" => @advisory,
             "writer" => %{"cd" => ".", "command" => "mix deps.update idna"}
           } = candidate

    text = drift([], audits: audits(idna_advisory()))
    assert text =~ "advisory mix.lock: idna 6.1.1 -> 6.1.2 (#{@advisory}"
  end

  @tag scenario: "testing/FR-1385/S2"
  test "an advisory deps.accepted names is no candidate" do
    accepted = "#{@advisory} idna the encoder sees only our own hostnames\n"
    out = drift(["--json"], audits: audits(idna_advisory(), accepted: accepted))

    assert JSON.decode!(out) == []
    refute drift([], audits: audits(idna_advisory(), accepted: accepted)) =~ "idna"
  end

  @tag scenario: "testing/FR-1385/S3"
  test "a direct dependency's breaking release is a candidate, a transitive one is not" do
    # hex.outdated exits 1 when anything is outdated; the rows decide.
    table =
      {"""
       Dependency  Current  Latest  Status
       jason       1.4.4    2.0.0   Update not possible
       hpax        1.0.0    2.0.0   Update not possible
       mint        1.6.2    1.7.1   Update possible

       Run `mix hex.outdated APP` to see requirements for a specific dependency.
       """, 1}

    requirements = %{
      "jason" =>
        {"""
         There is newer version of the dependency available 2.0.0 > 1.4.4!

         Source   Requirement  Up-to-date
         mix.exs  ~> 1.4       No
         """, 1},
      "hpax" =>
        {"""
         There is newer version of the dependency available 2.0.0 > 1.0.0!

         Source  Requirement  Up-to-date
         mint    ~> 0.1 or ~> 1.0  No
         """, 1}
    }

    out =
      drift(["--json"], audits: audits(audit([])), outdated: outdated(table, requirements))

    assert [candidate] = JSON.decode!(out)

    assert %{
             "kind" => "breaking",
             "package" => "jason",
             "requirement" => "~> 1.4",
             "version" => "1.4.4",
             "target" => "2.0.0",
             "project" => "."
           } = candidate
  end

  @tag scenario: "testing/FR-1385/S4"
  test "an audit or hex.outdated that cannot run fails the task naming it" do
    unfetched = {"** (Mix) could not fetch the advisory database: nxdomain\n", 1}

    error =
      assert_raise Mix.Error, fn ->
        drift(["--json"], audits: audits(unfetched))
      end

    assert error.message =~ "mix deps.audit: advisory feed unavailable"

    unreachable = {"** (Mix) Could not reach the hex registry: timeout\n", 1}

    error =
      assert_raise Mix.Error, fn ->
        drift(["--json"],
          audits: audits(audit([])),
          outdated: fn [], _dir -> unreachable end
        )
      end

    assert error.message =~ "mix hex.outdated could not run in .: "
    assert error.message =~ "Could not reach the hex registry"
  end

  @tag scenario: "testing/FR-1385/S4"
  test "a project is fetched before it is asked, and a failed fetch is its answer" do
    mix = fn status ->
      fn args, dir ->
        send(self(), {:mix, args, dir})
        {hd(args), if(hd(args) == "deps.get", do: status, else: 0)}
      end
    end

    assert DepsDrift.hex_outdated([], "/p", mix.(0)) == {"hex.outdated", 0}
    assert_received {:mix, ["deps.get", "--check-locked"], "/p"}
    assert DepsDrift.hex_outdated([], "/p", mix.(1)) == {"deps.get", 1}
  end

  @tag scenario: "testing/FR-1385/S3"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a test's fixture project is asked for no bump", %{tmp_dir: root} do
    for dir <- [".", "packages/a", "packages/a/test/fixtures/host"],
        file <- ~w(mix.exs mix.lock) do
      File.mkdir_p!(Path.join(root, dir))
      File.write!(Path.join([root, dir, file]), "%{}\n")
    end

    for args <- [~w(init -q), ~w(add .)], do: {_, 0} = System.cmd("git", args, cd: root)

    ask = fn [], dir ->
      send(self(), {:asked, Path.relative_to(Path.expand(dir), Path.expand(root))})
      @up_to_date
    end

    assert DepsDrift.candidates(root, audits: audits(audit([])), outdated: ask) == {:ok, []}
    assert_received {:asked, "packages/a"}
    refute_received {:asked, "packages/a/test/fixtures/host"}
  end

  @tag subject: "Gatehouse.DepsDrift.candidates/2/retired"
  test "a retired package hex.audit names is a candidate" do
    hex = {"Retired:\n  decimal 1.0.0 (security) overflow\nFound retired packages\n", 1}
    out = drift(["--json"], audits: audits(audit([]), hex: hex))

    assert [%{"kind" => "retired", "package" => "decimal", "version" => "1.0.0"}] =
             JSON.decode!(out)
  end
end
