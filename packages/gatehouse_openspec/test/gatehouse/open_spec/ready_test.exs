defmodule Gatehouse.OpenSpec.ReadyTest do
  # protects: a change's open tasks are read against a tree before any turn, and approval reports what that finds (verification/FR-1178); coding-loop/FR-833 one readiness check serves a gate run, a lane, a train and the command line; coding-loop/FR-10191 a build link into a gone deps cache is repointed before the gate
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Approve, Ready}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  @spec_delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1008` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1008/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  defp tasks(lines),
    do: "## 1. Work\n\n" <> Enum.map_join(lines, "\n", &("- [ ] " <> &1)) <> "\n"

  defp repo(root, changes) do
    config(root, [])
    for {id, files} <- changes, do: change(root, id, files)
    put(root, "packages/p/lib/mix/tasks/p.real.ex", "defmodule Mix.Tasks.P.Real do\nend\n")

    put(
      root,
      "mix.exs",
      "def aliases, do: [precommit: [\"format\"], \"p.alias\": [\"test\"]]\n"
    )

    git_init(root)
    commit(root, "fixture")
  end

  defp found(root, id, kind), do: for(%{kind: ^kind} = f <- Ready.change(root, id), do: f)

  @tag scenario: "verification/FR-1178/S1"
  test "verification/FR-1178/S1 a Mix task the tree does not define is an error naming it", %{
    tmp_dir: root
  } do
    line =
      "1.1 Count it. Verify `mix gatehouse.flake x --load 2` passes. Fault-injection plan: none"

    repo(root, %{"c" => %{"tasks.md" => tasks([line])}})

    assert [%{task: "1.1", level: :error, message: message}] = found(root, "c", :mix_task)
    assert message =~ "gatehouse.flake"
  end

  @tag scenario: "verification/FR-1178/S2"
  test "verification/FR-1178/S2 a defined, built-in, alias or self-created task is no finding", %{
    tmp_dir: root
  } do
    lines = [
      "1.1 Verify `mix p.real` and `mix test` and `mix precommit` and `mix p.alias`.",
      "1.2 Add `mix p.new` as a task. Verify it.",
      "1.3 Run it. Verify `mix p.new --fast` passes."
    ]

    repo(root, %{"c" => %{"tasks.md" => tasks(lines)}})

    assert found(root, "c", :mix_task) == []
  end

  @tag scenario: "verification/FR-1178/S2"
  test "verification/FR-1178/S2 text outside a Verify step is not read, and a tree git cannot read has none",
       %{tmp_dir: root} do
    repo(root, %{
      "c" => %{"tasks.md" => tasks(["1.1 Replace `mix old.thing` by hand. Verify it."])}
    })

    assert found(root, "c", :mix_task) == []

    parsed = Gatehouse.OpenSpec.Tasks.parse(tasks(["1.1 {tier: gate} Verify `mix nope.nope`."]))
    unreadable = Ready.tasks(Path.join(root, "missing"), "c", parsed)
    assert Enum.map(unreadable, & &1.kind) == [:estimate]
  end

  @tag scenario: "verification/FR-1178/S3"
  test "verification/FR-1178/S3 a task that waits for an open change and an open dependency are errors",
       %{tmp_dir: root} do
    repo(root, %{
      "c" => %{"tasks.md" => tasks(["1.1 After `x` lands, wire it in"])},
      "x" => %{"tasks.md" => tasks(["1.1 Other"])}
    })

    put(root, "openspec/changes/c/.openspec.yaml", "status: draft\ndepends_on: [y]\n")
    put(root, "openspec/changes/y/.openspec.yaml", "status: draft\n")
    put(root, "openspec/changes/y/tasks.md", tasks(["1.1 Its own work"]))

    assert [%{task: "1.1", level: :error, message: waits}] = found(root, "c", :waits)
    assert waits =~ "x"
    assert [%{task: nil, level: :error, message: depends}] = found(root, "c", :depends)
    assert depends =~ "y"

    put(root, "openspec/changes/x/tasks.md", "## 1. Work\n\n- [x] 1.1 Other\n")
    assert found(root, "c", :waits) == []

    File.rm_rf!(Path.join(root, "openspec/changes/x"))
    assert found(root, "c", :waits) == []
  end

  @tag scenario: "verification/FR-1178/S4"
  test "verification/FR-1178/S4 a task without a token estimate is a warning, a sized one is not",
       %{tmp_dir: root} do
    repo(root, %{
      "c" => %{
        "tasks.md" =>
          tasks([
            "1.1 Plain in `lib/a.ex` proves `verification/FR-1178/S4` {tier: deep}",
            "1.2 Sized in `lib/a.ex` proves `verification/FR-1178/S4` {tokens: 20000} {tier: deep}"
          ])
      }
    })

    assert [%{task: "1.1", level: :warning, kind: :estimate}] = Ready.change(root, "c")
  end

  @tag scenario: "verification/FR-1178/S5"
  test "verification/FR-1178/S5 approval carries the findings and still approves", %{
    tmp_dir: root
  } do
    line = "1.1 Build. Verify `mix gatehouse.flake` passes. {no-behavior: build} {tokens: 1000}"

    repo(root, %{
      "c" => %{
        "proposal.md" => @proposal,
        "specs/verification/spec.md" => @spec_delta,
        "tasks.md" => tasks([line])
      }
    })

    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.approve", ["c", "--check"])|

    {out, 0} =
      System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
        cd: Path.expand("../../..", __DIR__),
        env: [{"GATEHOUSE_ACTOR", "person"}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    assert out =~ "would approve c"
    assert out =~ "c 1.1"
    assert out =~ "gatehouse.flake"

    assert {:ok, %{approved: ["c"], ready: [%{task: "1.1", kind: :mix_task, message: message}]}} =
             Approve.approve(root, ["c"], actor: :person)

    assert message =~ "gatehouse.flake"
  end

  describe "coding-loop/FR-833" do
    @mismatch """
    Unchecked dependencies for environment test:
    * ash (Hex package)
      lock mismatch: the dependency is out of date. To fetch locked version run "mix deps.get"
    ** (Mix) Can't continue due to errors on dependencies
    """

    # A mix stand-in: `deps.loadpaths` fails with the lock mismatch until a
    # `deps.get` ran; each call goes to the test process.
    defp mix_stub(dir) do
      test = self()

      fn ["mix" | args], ^dir, _env ->
        send(test, {:mix, args})

        case args do
          ["deps.get"] ->
            File.write!(Path.join(dir, "fetched"), "")
            {"", 0}

          ["deps.loadpaths" | _] ->
            if File.exists?(Path.join(dir, "fetched")), do: {"", 0}, else: {@mismatch, 1}
        end
      end
    end

    defp mix_calls do
      receive do
        {:mix, args} -> [args | mix_calls()]
      after
        0 -> []
      end
    end

    defp ready_task(dir, cmd) do
      Gatehouse.Config.with_scoped(:ready_cmd, cmd, fn ->
        capture_io(fn -> Mix.Tasks.Gatehouse.Worktree.Ready.run([dir]) end)
      end)
    end

    @tag scenario: "coding-loop/FR-833/S1"
    test "coding-loop/FR-833/S1 the command names a mismatch and fetches it", %{tmp_dir: dir} do
      out = ready_task(dir, mix_stub(dir))

      assert mix_calls() == [
               ["deps.loadpaths", "--no-compile"],
               ["deps.get"],
               ["deps.loadpaths", "--no-compile"]
             ]

      assert out =~ "ready"
    end

    @tag scenario: "coding-loop/FR-833/S2"
    test "coding-loop/FR-833/S2 the command refuses a dangling build link", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "_build/test/lib/x"))
      File.ln_s!("../../../../deps/x/priv", Path.join(dir, "_build/test/lib/x/priv"))

      error =
        assert_raise Mix.Error, fn -> ready_task(dir, fn _argv, _dir, _env -> {"", 0} end) end

      assert error.message =~ "x"
      assert error.message =~ "mix gatehouse.worktree.warm"
    end

    # RESHER slots on 178 on 2026-12-19: every gate exited 75 on links into a deps cache that was gone.
    @tag scenario: "coding-loop/FR-10191/S1"
    test "a build link into a gone deps cache reaches the worktree's own deps/ and is not refused",
         %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "deps/x/priv"))
      File.mkdir_p!(Path.join(dir, "_build/test/lib/x"))
      link = Path.join(dir, "_build/test/lib/x/priv")
      File.ln_s!(Path.join(dir, "cache/deps-gone/deps/x/priv"), link)

      assert :ok = Gatehouse.OpenSpec.WorktreeReady.check(dir, cmd: fn _, _, _ -> {"", 0} end)
      assert File.read_link!(link) == Path.join(dir, "deps/x/priv")
    end

    # RESHER slots on 178 on 2026-12-22: deps fetched again left picosat_elixir/priv empty and every gate refused.
    defp unbuilt!(dir) do
      File.mkdir_p!(Path.join(dir, "deps/nif/c_src"))
      File.mkdir_p!(Path.join(dir, "deps/nif/priv"))
    end

    defp compile_stub(built) do
      test = self()

      fn
        ["mix", "deps.loadpaths" | _], _dir, _env ->
          {"", 0}

        argv, dir, env ->
          send(test, {:compile, argv, env})
          if built, do: File.write!(Path.join(dir, "deps/nif/priv/nif.so"), "")
          {"", if(built, do: 0, else: 1)}
      end
    end

    @tag scenario: "coding-loop/FR-10475/S1"
    test "a native dependency without its library is compiled once and the check passes",
         %{tmp_dir: dir} do
      unbuilt!(dir)

      assert :ok = Gatehouse.OpenSpec.WorktreeReady.check(dir, cmd: compile_stub(true))

      assert_received {:compile, ["mix", "deps.compile", "nif", "--force"], [{"MIX_ENV", "test"}]}
      refute_received {:compile, _, _}
    end

    @tag scenario: "coding-loop/FR-10475/S2"
    test "a native dependency its one compile does not mend is refused", %{tmp_dir: dir} do
      unbuilt!(dir)

      assert {:refused, :not_ready, line} =
               Gatehouse.OpenSpec.WorktreeReady.check(dir, cmd: compile_stub(false))

      assert line =~ "nif has native code and no built shared object"
      assert_received {:compile, _, _}
      refute_received {:compile, _, _}
    end

    @tag scenario: "coding-loop/FR-833/S3"
    test "coding-loop/FR-833/S3 the gate run's check is the same function" do
      source =
        Path.expand("../../../../lagrange_loop/lib/lagrange/loop/ready.ex", __DIR__)
        |> File.read!()

      refute source =~ "deps.loadpaths"
      refute source =~ "deps.get"
      assert source =~ "Gatehouse.OpenSpec.WorktreeReady.check("
    end

    test "a fetch that does not mend the lock refuses, naming the cause", %{tmp_dir: dir} do
      failing = fn ["mix" | args], _dir, _env ->
        if args == ["deps.get"], do: {"Failed to fetch ash\n", 1}, else: {@mismatch, 1}
      end

      assert {:refused, :not_ready, line} =
               Gatehouse.OpenSpec.WorktreeReady.check(dir, cmd: failing)

      assert line =~ "dependencies do not match mix.lock after one mix deps.get"
      assert line =~ "Failed to fetch ash"
    end
  end
end
