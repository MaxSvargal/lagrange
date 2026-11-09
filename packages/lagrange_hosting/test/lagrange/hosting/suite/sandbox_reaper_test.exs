defmodule Lagrange.Hosting.Suite.SandboxReaperTest do
  @moduledoc """
  The orphan sweep's proof of ownership (`testing/FR-922`). Every case drives a stub: a
  real daemon holds somebody's live sandboxes.
  """

  use ExUnit.Case, async: true
  # guards: the test reaper removes only what an exited run of this worktree marked

  alias Lagrange.Hosting.Suite.{RunMark, SandboxReaper}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @sandbox "sandbox-1"
  @container "c0ffee"
  @listing @sandbox <> " " <> @container <> "\n"

  describe "a mark of an exited run of this worktree" do
    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reaps-marked-container-of-exited-run"
    test "removes the container it names, and goes", %{tmp_dir: dir} do
      path = mark(dir, exited_pid(), [@sandbox])

      assert SandboxReaper.reap_stale!(marks: dir, runner: runner(@listing)) == [@container]

      assert_receive {:ran, ["rm", "--force", @container]}
      refute File.exists?(path)
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/goes-when-container-already-gone"
    test "goes when the container is already gone", %{tmp_dir: dir} do
      path = mark(dir, exited_pid(), [@sandbox])

      assert SandboxReaper.reap_stale!(marks: dir, runner: runner("")) == []

      refute_received {:ran, ["rm" | _]}
      refute File.exists?(path)
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/keeps-mark-removal-failed"
    test "stays, and reports nothing, when the removal fails", %{tmp_dir: dir} do
      path = mark(dir, exited_pid(), [@sandbox])

      run = fn
        "docker", ["ps" | _], _opts -> {@listing, 0}
        "docker", ["rm" | _], _opts -> {"in use", 1}
      end

      assert SandboxReaper.reap_stale!(marks: dir, runner: run) == []
      assert File.exists?(path)
    end
  end

  describe "what no exited run of this worktree marked" do
    @tag subject:
           "Lagrange.Hosting.Suite.SandboxReaper/leaves-unmarked-whatever-its-age-or-mounts"
    test "leaves a container its mark does not name", %{tmp_dir: dir} do
      mark(dir, exited_pid(), ["another-sandbox"])

      assert SandboxReaper.reap_stale!(marks: dir, runner: runner(@listing)) == []
      refute_received {:ran, ["rm" | _]}
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/leaves-concurrent-run"
    test "leaves a concurrent run's container", %{tmp_dir: dir} do
      path = mark(dir, System.pid(), [@sandbox])

      assert SandboxReaper.reap_stale!(marks: dir, runner: runner(@listing)) == []
      refute_received {:ran, _}
      assert File.exists?(path)
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/asks-nothing-without-a-mark"
    test "asks the daemon nothing when no mark is abandoned", %{tmp_dir: dir} do
      assert SandboxReaper.reap_stale!(marks: dir, runner: runner(@listing)) == []
      refute_received {:ran, _}
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/leaves-other-worktree"
    test "leaves another worktree's container, whose mark is under its own build path", %{
      tmp_dir: dir
    } do
      theirs = Path.join(dir, "their_build/sandbox_marks/container")
      File.mkdir_p!(theirs)
      mark(theirs, exited_pid(), [@sandbox])

      assert SandboxReaper.reap_stale!(marks: Path.join(dir, "ours"), runner: runner(@listing)) ==
               []

      refute_received {:ran, ["rm" | _]}
    end
  end

  describe "the listing" do
    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/asks-daemon-only-containers-ex-sandbox-s"
    test "asks the daemon only for containers ex_sandbox's docker mechanism created", %{
      tmp_dir: dir
    } do
      mark(dir, exited_pid(), [@sandbox])

      SandboxReaper.reap_stale!(marks: dir, runner: runner(@listing))

      assert_receive {:ran,
                      [
                        "ps",
                        "-a",
                        "--filter",
                        "label=ex_sandbox.mechanism=docker",
                        "--format",
                        ~s({{.Label "ex_sandbox.sandbox_id"}} {{.ID}})
                      ]}
    end
  end

  describe "marking" do
    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/marks-before-docker-create"
    test "a Docker provision is marked by the time the mechanism runs, others are not" do
      :ok = RunMark.attach()
      docker = "sandbox-" <> Ash.UUID.generate()
      other = "sandbox-" <> Ash.UUID.generate()
      file = Path.join(RunMark.dir(:container), System.pid())

      marked =
        ExSandbox.Telemetry.span(:provision, ExSandbox.Mechanism.Docker, sandbox(docker), fn ->
          File.read!(file)
        end)

      ExSandbox.Telemetry.span(:provision, ExSandbox.Mechanism.Beam, sandbox(other), fn -> :ok end)

      assert docker in String.split(marked, "\n")
      refute other in String.split(File.read!(file), "\n")
    end

    defp sandbox(id), do: %{id: id, owner_ref: "test"}
  end

  describe "a daemon that will not answer" do
    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/reports-nothing-listing-fails"
    test "reports nothing and keeps the mark when the listing fails", %{tmp_dir: dir} do
      path = mark(dir, exited_pid(), [@sandbox])
      run = fn "docker", ["ps" | _], _opts -> {"Cannot connect to the Docker daemon", 1} end

      assert SandboxReaper.reap_stale!(marks: dir, runner: run) == []
      assert File.exists?(path)
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/survives-runner-raises"
    test "survives a runner that raises", %{tmp_dir: dir} do
      mark(dir, exited_pid(), [@sandbox])

      assert SandboxReaper.reap_stale!(marks: dir, runner: fn _, _, _ -> raise "no docker" end) ==
               []
    end

    @tag subject: "Lagrange.Hosting.Suite.SandboxReaper/never-raises"
    test "answers [] when anything else raises" do
      assert SandboxReaper.reap_stale!(marks: :not_a_path) == []
    end
  end

  defp runner(listing) do
    test = self()

    fn "docker", args, _opts ->
      send(test, {:ran, args})

      case args do
        ["ps" | _rest] -> {listing, 0}
        ["rm" | _rest] -> {@container <> "\n", 0}
      end
    end
  end

  defp mark(dir, pid, names) do
    path = Path.join(dir, to_string(pid))
    File.write!(path, Enum.map_join(names, &(&1 <> "\n")))
    path
  end

  defp exited_pid do
    {output, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(output)
  end
end
