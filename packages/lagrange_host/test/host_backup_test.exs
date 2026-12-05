# protects: lagrange-host-backup sends a verified bundle of every bare repository and a listed dump of every database to the day's directory on the target, keeps seven days, ends 1 on a dump that fails its check and writes one event per run (deployment/FR-2025/S1 to S4)
defmodule LagrangeHost.HostBackupTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "host_backup/files/lagrange-host-backup")

  @stubs %{
    "ssh" => ~S"""
    #!/bin/sh
    for a; do last="$a"; done
    exec sh -c "$last"
    """,
    "runuser" => ~S"""
    #!/bin/sh
    shift 3
    exec "$@"
    """,
    "psql" => ~S"""
    #!/bin/sh
    case "$*" in
    *"select 1"*) [ -z "${STUB_NO_PG:-}" ] || exit 2; echo 1 ;;
    *) printf 'app\nshop\n' ;;
    esac
    """,
    "pg_dumpall" => ~S"""
    #!/bin/sh
    echo "CREATE ROLE loop;"
    """,
    "pg_dump" => ~S"""
    #!/bin/sh
    for a; do db="$a"; done
    if [ "$db" = "${STUB_BAD_DB:-}" ]; then echo "broken $db"; else echo "PGDMP $db"; fi
    """,
    "pg_restore" => ~S"""
    #!/bin/sh
    for a; do f="$a"; done
    grep -q '^PGDMP' "$f"
    """
  }

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        cd: opts[:cd] || ".",
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    out
  end

  defp mirror(dir, name, commit?) do
    path = Path.join(dir, "srv/git/#{name}.git")
    git(~w(init -q --bare --initial-branch=main #{path}))

    if commit? do
      work = Path.join(dir, "work-#{String.replace(name, "/", "-")}")
      git(~w(init -q --initial-branch=main #{work}))
      git(~w(commit -q --allow-empty -m first), cd: work)
      git(~w(push -q #{path} main), cd: work)
    end

    path
  end

  defp run(dir, env \\ []) do
    bin = Path.join(dir, "stubs")
    File.mkdir_p!(bin)

    for {name, text} <- @stubs do
      File.write!(Path.join(bin, name), text)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "stage"))

    System.cmd(@script, [],
      stderr_to_stdout: true,
      env:
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"TMPDIR", Path.join(dir, "stage")},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"LAGRANGE_HOST_BACKUP_TARGET", "loop@backup:" <> Path.join(dir, "remote")},
          {"LAGRANGE_HOST_BACKUP_KEY", Path.join(dir, "key")},
          {"LAGRANGE_HOST_BACKUP_KNOWN_HOSTS", Path.join(dir, "known_hosts")},
          {"LAGRANGE_HOST_BACKUP_MIRRORS", Path.join(dir, "srv/git")},
          {"LAGRANGE_HOST_BACKUP_EVENTS", Path.join(dir, "events.jsonl")}
        ] ++ env
    )
  end

  defp today, do: Date.utc_today() |> Date.to_iso8601()
  defp day(dir), do: Path.join([dir, "remote", today()])

  defp events(dir) do
    dir
    |> Path.join("events.jsonl")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
  end

  describe "deployment/FR-2025/S1" do
    @describetag scenario: "deployment/FR-2025/S1"

    test "every bare repository goes as a verified bundle and every database as a listed dump",
         %{tmp_dir: dir} do
      mirror(dir, "lagrange", true)
      mirror(dir, "products/resher", true)
      mirror(dir, "fresh", false)

      {out, 0} = run(dir)
      day = day(dir)

      assert day |> Path.join("git") |> File.ls!() |> Enum.sort() ==
               ["lagrange.bundle", "products__resher.bundle"],
             out

      check = Path.join(dir, "check")
      git(~w(init -q #{check}))

      for bundle <- Path.wildcard(Path.join(day, "git/*.bundle")),
          do: assert(git(["bundle", "verify", bundle], cd: check) =~ "is okay")

      assert day |> Path.join("pg") |> File.ls!() |> Enum.sort() ==
               ["app.dump", "globals.sql", "shop.dump"]

      assert {_, 0} = System.cmd("sha256sum", ["-c", "--quiet", "SHA256SUMS"], cd: day)
      refute File.exists?(day <> ".part")

      assert [
               %{
                 "event" => "host_backup",
                 "status" => "ok",
                 "repos" => 2,
                 "databases" => 2,
                 "empty" => "fresh"
               } = event
             ] = events(dir)

      assert event["day"] == today()
      assert out =~ ~s("event":"host_backup")
      assert dir |> Path.join("stage") |> File.ls!() == []
    end
  end

  describe "deployment/FR-2025/S2" do
    @describetag scenario: "deployment/FR-2025/S2"

    test "the target keeps the newest seven days and nothing else it holds", %{tmp_dir: dir} do
      mirror(dir, "lagrange", true)
      old = for d <- 1..8, do: "2000-01-0#{d}"
      for d <- old ++ ["notes"], do: File.mkdir_p!(Path.join([dir, "remote", d]))

      {out, 0} = run(dir)

      assert dir |> Path.join("remote") |> File.ls!() |> Enum.sort() ==
               Enum.sort(Enum.drop(old, 2) ++ [today(), "notes"]),
             out
    end
  end

  describe "deployment/FR-2025/S3" do
    @describetag scenario: "deployment/FR-2025/S3"

    test "a dump that fails pg_restore --list fails the run, and the rest still goes",
         %{tmp_dir: dir} do
      mirror(dir, "lagrange", true)

      {out, 1} = run(dir, [{"STUB_BAD_DB", "shop"}])

      assert out =~ "dump of database shop failed its pg_restore --list"

      assert day(dir) |> Path.join("pg") |> File.ls!() |> Enum.sort() == [
               "app.dump",
               "globals.sql"
             ]

      assert File.exists?(Path.join(day(dir), "git/lagrange.bundle"))
      assert [%{"status" => "failed", "failures" => failures}] = events(dir)
      assert failures =~ "shop"
    end
  end

  describe "deployment/FR-2025/S4" do
    @describetag scenario: "deployment/FR-2025/S4"

    test "a host whose Postgres does not answer backs up its repositories and says so",
         %{tmp_dir: dir} do
      mirror(dir, "lagrange", true)

      {out, 0} = run(dir, [{"STUB_NO_PG", "1"}])

      assert out =~ "no local Postgres answers"
      assert day(dir) |> Path.join("pg") |> File.ls!() == []
      assert [%{"status" => "ok", "repos" => 1, "databases" => 0}] = events(dir)
    end
  end
end
