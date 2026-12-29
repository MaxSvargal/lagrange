defmodule Gatehouse.GatesBaseScopeTest do
  @moduledoc """
  A prepush scopes its mirror and base ref to its own run (`testing/FR-1234`):
  its steps read them, while another process on the node, the test here,
  still reads its own base.
  """
  # protects: a prepush's mirror and base ref reach only its own run, so a run beside it keeps its base line
  # guards: Gatehouse.Gates.run_gate(:prepush) and Gatehouse.Base.with_ref/2 setting node-wide overrides
  use ExUnit.Case, async: true

  alias Gatehouse.{Base, Config, Gates}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  # The one step tells the test what it reads, then waits for the test's word,
  # so the test reads its own base while the run still holds the mirror. The
  # test is the last process in the step's `$callers`.
  defmodule Gate do
    @moduledoc false
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "reads",
          run: fn _ ->
            test = List.last(Process.get(:"$callers"))
            root = Gatehouse.Config.root()
            send(test, {:reads, self(), Gatehouse.Base.describe(root), Gatehouse.Base.ref(root)})

            receive do
              :go -> :ok
            end
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  # A bare remote and a checkout `work` whose `main` tracks `origin/main`.
  setup %{tmp_dir: tmp} do
    remote = Path.join(tmp, "remote.git")
    work = Path.join(tmp, "work")
    git!(tmp, ["init", "-q", "--bare", "-b", "main", remote])
    git!(tmp, ["clone", "-q", remote, work])
    git!(work, ["checkout", "-q", "-B", "main"])
    File.write!(Path.join(work, ".gitignore"), "/_build/\n")
    git!(work, ["add", "-A"])
    git!(work, ["commit", "-q", "-m", "first"])
    git!(work, ["push", "-q", "-u", "origin", "main"])

    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:base_env, :unset)
    Config.put_scoped(:root, work)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    Config.put_scoped(:disk_free_bytes, 100 * @gib)
    %{work: work}
  end

  test "the run's steps judge against the mirror, and the test's own base is untouched",
       %{work: work} do
    run = Task.async(fn -> Gates.main(:prepush, [gates: Gate], []) end)

    assert_receive {:reads, step, line, ref}, 60_000
    assert line =~ "base: origin/main at "
    assert line =~ "the mirror of main"
    assert ref == "origin/main"

    # The run is still inside its step: the test reads no mirror and no ref of it.
    assert Config.override(:base_mirror) == nil
    assert Config.override(:base) == nil
    assert Base.describe(work) == "base: origin/main (from default)"

    send(step, :go)
    Task.await(run, 60_000)

    assert Config.override(:base_mirror) == nil
    assert Config.override(:base) == nil
  end
end
