defmodule Lagrange.Hosting.Suite.SandboxReaperTest do
  @moduledoc """
  The orphan sweep's gates and age floor (`testing/FR-922`). Every case drives a
  stub: a real daemon holds somebody's live sandboxes.
  """

  use ExUnit.Case, async: true
  # guards: the test reaper removes only old, labelled, scratch-mounted containers

  alias Lagrange.Hosting.Suite.SandboxReaper

  @id "c0ffee"

  describe "the scratch-mount gate" do
    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/reaps-container-old-enough-whose-mount-under"
    test "reaps a container old enough whose mount is under the temporary directory" do
      assert SandboxReaper.reap_stale!(runner: runner(payload(hours_ago(9), [scratch("a")]))) ==
               [@id]

      assert_receive {:ran, ["rm", "--force", @id]}
    end

    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/leaves-container-whose-mounts-all-outside-temporary"
    test "leaves a container whose mounts are all outside the temporary directory" do
      payload = payload(hours_ago(9), ["/srv/product/storage/workspaces/a", "/etc/localtime"])

      assert SandboxReaper.reap_stale!(runner: runner(payload)) == []
      refute_received {:ran, ["rm" | _]}
    end

    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/reaps-any-mount-scratch-even-alongside-mounts"
    test "reaps when any one mount is scratch, even alongside mounts that are not" do
      payload = payload(hours_ago(9), ["/etc/localtime", scratch("b")])

      assert SandboxReaper.reap_stale!(runner: runner(payload)) == [@id]
    end

    # macOS reports `/var/folders/...` from `tmp_dir!/0` and `/private/var/...`
    # from the daemon, or the other way round depending on which side resolved
    # the symlink. Both spellings name the same directory and both have to pass.
    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/accepts-mount-under-either-spelling-macos-private"
    test "accepts the mount under either spelling of the macOS /private symlink" do
      tmp = tmp_root()
      bare = String.replace_prefix(tmp, "/private", "")
      private = "/private" <> bare

      assert SandboxReaper.reap_stale!(runner: runner(payload(hours_ago(9), [bare <> "/w"]))) ==
               [@id]

      assert SandboxReaper.reap_stale!(runner: runner(payload(hours_ago(9), [private <> "/w"]))) ==
               [@id]
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reaps-mount-under-storage-root"
    test "reaps a container whose mount is under the storage root" do
      root = "/work/checkout/tmp/storage"
      mount = root <> "/owner-1/workspaces/a"

      assert SandboxReaper.reap_stale!(
               runner: runner(payload(hours_ago(9), [mount])),
               storage_root: root
             ) == [@id]

      assert SandboxReaper.reap_stale!(
               runner: runner(payload(hours_ago(9), [mount])),
               storage_root: nil
             ) == []
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reads-configured-storage-root"
    test "takes the storage root from the storage package by default" do
      mount = Path.join(Lagrange.Storage.Filesystem.root(), "owner-1/workspaces/a")

      assert SandboxReaper.reap_stale!(runner: runner(payload(hours_ago(9), [mount]))) == [@id]
    end

    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/does-accept-sibling-directory-whose-name-merely"
    test "does not accept a sibling directory whose name merely starts with the temporary one" do
      tmp = tmp_root()

      assert SandboxReaper.reap_stale!(runner: runner(payload(hours_ago(9), [tmp <> "-keep/w"]))) ==
               []
    end
  end

  describe "the age floor" do
    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/leaves-container-younger-than-floor-scratch-mount"
    test "leaves a container younger than the floor, scratch mount and all" do
      payload = payload(minutes_ago(3), [scratch("c")])

      assert SandboxReaper.reap_stale!(runner: runner(payload), exists?: fn _ -> true end) == []
      refute_received {:ran, ["rm" | _]}
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reaps-young-container-whose-scratch-gone"
    test "reaps a container younger than the floor whose scratch workspace is gone" do
      payload = payload(minutes_ago(3), [scratch("gone")])

      assert SandboxReaper.reap_stale!(runner: runner(payload), exists?: fn _ -> false end) ==
               [@id]
    end

    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/leaves-young-container-outside-scratch-gone"
    test "leaves a young container whose missing mount is not scratch" do
      payload = payload(minutes_ago(3), ["/srv/product/storage/workspaces/a"])

      assert SandboxReaper.reap_stale!(runner: runner(payload), exists?: fn _ -> false end) == []
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reaps-container-floor-exactly"
    test "reaps a container at the floor exactly" do
      payload = payload(seconds_ago(120), [scratch("d")])

      assert SandboxReaper.reap_stale!(runner: runner(payload), older_than_seconds: 120) == [@id]
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/honours-older-than-seconds-caller-narrows"
    test "honours an older_than_seconds the caller narrows" do
      payload = payload(seconds_ago(100), [scratch("e")])

      assert SandboxReaper.reap_stale!(
               runner: runner(payload),
               older_than_seconds: 120,
               exists?: fn _ -> true end
             ) == []
    end
  end

  describe "the label filter" do
    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/asks-daemon-only-containers-ex-sandbox-s"
    test "asks the daemon only for containers ex_sandbox's docker mechanism created" do
      SandboxReaper.reap_stale!(runner: runner(payload(hours_ago(9), [scratch("f")])))

      assert_receive {:ran, ["ps", "-aq", "--filter", "label=ex_sandbox.mechanism=docker"]}
    end
  end

  describe "a daemon that will not answer" do
    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reports-nothing-does-raise-inspect-fails"
    test "reports nothing and does not raise when the inspect fails" do
      run = fn
        "docker", ["ps" | _], _opts -> {@id <> "\n", 0}
        "docker", ["inspect" | _], _opts -> {"Error: No such object", 1}
      end

      assert SandboxReaper.reap_stale!(runner: run) == []
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reports-nothing-listing-fails"
    test "reports nothing when the listing fails" do
      run = fn "docker", ["ps" | _], _opts -> {"Cannot connect to the Docker daemon", 1} end

      assert SandboxReaper.reap_stale!(runner: run) == []
    end

    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/does-report-container-whose-removal-failed-removed"
    test "does not report a container whose removal failed as removed" do
      test = self()
      payload = payload(hours_ago(9), [scratch("g")])

      run = fn
        "docker", ["ps" | _], _opts ->
          {@id <> "\n", 0}

        "docker", ["inspect" | _], _opts ->
          {payload, 0}

        "docker", ["rm" | _] = args, _opts ->
          send(test, {:ran, args})
          {"in use", 1}
      end

      assert SandboxReaper.reap_stale!(runner: run) == []
      assert_receive {:ran, ["rm", "--force", @id]}
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/survives-runner-raises"
    test "survives a runner that raises" do
      assert SandboxReaper.reap_stale!(runner: fn _, _, _ -> raise "no docker" end) == []
    end
  end

  defp runner(payload) do
    test = self()

    fn "docker", args, _opts ->
      send(test, {:ran, args})

      case args do
        ["ps" | _rest] -> {@id <> "\n", 0}
        ["inspect" | _rest] -> {payload, 0}
        ["rm" | _rest] -> {@id <> "\n", 0}
      end
    end
  end

  defp payload(created, sources), do: Enum.join([created | sources], "\n") <> "\n"

  defp scratch(name), do: Path.join(tmp_root(), name)

  defp tmp_root, do: String.trim_trailing(System.get_env("TMPDIR", "/tmp"), "/")

  defp hours_ago(n), do: seconds_ago(n * 60 * 60)
  defp minutes_ago(n), do: seconds_ago(n * 60)

  defp seconds_ago(n) do
    DateTime.utc_now() |> DateTime.add(-n, :second) |> DateTime.to_iso8601()
  end
end
