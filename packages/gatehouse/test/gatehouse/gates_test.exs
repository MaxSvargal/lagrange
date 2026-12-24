defmodule Gatehouse.GatesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result, Step}

  defp pass(name, opts \\ []),
    do: struct!(Step, [name: name, run: fn _ -> :ok end, fix: {:edit, "x"}] ++ opts)

  defp fail(name, message, opts),
    do: struct!(Step, [name: name, run: fn _ -> Mix.raise(message) end] ++ opts)

  defp ceiling,
    do:
      fail("design.lint", "lib/a.ex lines 55 > 51 allowed",
        needs: ["compile"],
        fix: {:edit, "the ceiling row"}
      )

  defp gettext,
    do:
      fail("gettext", "vocabulary.pot is out of date",
        needs: ["compile"],
        fix: {:run, "mix gettext.extract --merge"}
      )

  defp lists, do: %{precommit: [pass("compile"), pass("format")], prepush: [pass("compile")]}

  @tag subject: "Gatehouse.Gates/verification-fr-044-s1-two"
  test "verification/FR-044/S1 two independent failures are reported in one run" do
    results = Gates.run([pass("compile"), ceiling(), gettext(), pass("effects.check")])

    assert Enum.map(results, &{&1.step.name, &1.status}) == [
             {"compile", :ok},
             {"design.lint", :failed},
             {"gettext", :failed},
             {"effects.check", :ok}
           ]

    error = assert_raise Mix.Error, fn -> Gates.report("precommit", results) end
    assert error.message =~ "2 failed, 0 skipped: design.lint, gettext"
    assert_received {:mix_shell, :error, ["lib/a.ex lines 55 > 51 allowed"]}
    assert_received {:mix_shell, :error, ["vocabulary.pot is out of date"]}
  end

  @tag subject: "Gatehouse.Gates/verification-fr-044-s2-failed"
  test "verification/FR-044/S2 a failed compile skips its dependents, naming compile" do
    compile = fail("compile", "undefined function", fix: {:edit, "the compiler's file:line"})
    format = pass("format")
    lint = pass("design.lint", needs: ["compile"])
    sync = pass("openspec.ash.sync", needs: ["compile"])

    results = Gates.run([compile, format, lint, sync])

    assert Enum.map(results, &{&1.step.name, &1.status, &1.blocked_by}) == [
             {"compile", :failed, []},
             {"format", :ok, []},
             {"design.lint", :blocked, ["compile"]},
             {"openspec.ash.sync", :blocked, ["compile"]}
           ]

    assert Gates.summary(results) =~ ~r/design\.lint\s+skipped, compile failed/
    error = assert_raise Mix.Error, fn -> Gates.report("precommit", results) end
    assert error.message =~ "1 failed, 2 skipped"
  end

  # The built-in `compile` and `format` steps, with their tiers as
  # `Gatehouse.Steps` declares them; `format` checks a fixture tree holding an unformatted file; `gettext` stands in
  # for an extraction the fixture breaks and reports that it started.
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.Gates/verification-fr-044-s3-cheap"
  test "verification/FR-044/S3 a cheap red skips the other tiers", %{tmp_dir: dir} do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_TIERS" => nil})
    File.write!(Path.join(dir, ".formatter.exs"), ~s([inputs: ["lib/**/*.ex"]]\n))
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do\ndef f(  x ),do: x\nend\n")
    parent = self()

    format = %{
      Gatehouse.Steps.step(:format)
      | run: fn _ ->
          case System.cmd("mix", ["format", "--check-formatted"],
                 cd: dir,
                 stderr_to_stdout: true
               ) do
            {_, 0} -> :ok
            {out, _} -> Mix.raise("lib/a.ex is not formatted\n" <> out)
          end
        end
    }

    gettext = %{
      gettext()
      | run: fn _ ->
          send(parent, :gettext_started)
          Mix.raise("default.pot is out of date")
        end
    }

    compile = %{Gatehouse.Steps.step(:compile) | run: fn _ -> :ok end}
    results = Gates.run([compile, format, gettext])

    assert Enum.map(results, &{&1.step.name, &1.status, &1.blocked_by}) == [
             {"compile", :ok, []},
             {"format", :failed, []},
             {"gettext", :blocked, ["format"]}
           ]

    refute_received :gettext_started
    error = assert_raise Mix.Error, fn -> Gates.report("precommit", results) end
    assert error.message =~ "1 failed, 1 skipped: format"
  end

  @tag subject: "Gatehouse.Gates/step-whose-prerequisite-was-skipped"
  test "a step whose prerequisite was skipped is skipped too" do
    results =
      Gates.run([
        fail("compile", "x", fix: {:edit, "x"}),
        pass("a", needs: ["compile"]),
        pass("b", needs: ["a"])
      ])

    assert Enum.map(results, & &1.status) == [:failed, :blocked, :blocked]
  end

  @tag subject: "Gatehouse.Gates/step-after-nothing-holds-back-nothing"
  test "a step that starts after nothing leaves the next step after the one before it" do
    seen = self()

    held =
      pass("a",
        run: fn _ ->
          send(seen, {:held, self()})
          assert_receive :go, 5_000
        end
      )

    beside = pass("beside", after: [])
    next = pass("b")

    run =
      Task.async(fn ->
        Gates.run([held, beside, next], on_result: &send(seen, {:result, &1.step.name}))
      end)

    assert_receive {:held, step}
    assert_receive {:result, "beside"}
    refute_receive {:result, "b"}, 100
    send(step, :go)

    assert [_, _, _] = Task.await(run)
    assert_received {:result, "a"}
    assert_received {:result, "b"}
  end

  @tag subject: "Gatehouse.Gates/compile-exits-failure-not-end"
  test "a compile that exits is a failure, not the end of the run" do
    exiting = struct!(Step, name: "compile", run: fn _ -> exit({:shutdown, 1}) end, fix: nil)
    results = Gates.run([exiting, pass("format")])
    assert Enum.map(results, & &1.status) == [:failed, :ok]
  end

  @tag subject: "Gatehouse.Gates/invalid-utf8-output-prefixed"
  test "a step side by side with another that prints invalid UTF-8 is prefixed, not the end of the run" do
    garbled = pass("deps.audit", run: fn _ -> IO.puts("feed: " <> <<167>>) end, after: [])

    output =
      ExUnit.CaptureIO.capture_io(fn ->
        assert Enum.map(Gates.run([garbled, pass("format")]), & &1.status) == [:ok, :ok]
      end)

    assert output =~ "[deps.audit] feed: �"
  end

  @tag subject: "Gatehouse.Gates/scoped-step-diff-cannot-affect"
  test "a scoped step the diff cannot affect is unaffected, and runs with the planner's argv" do
    seen = self()
    format = pass("format", scope: "format", run: fn argv -> send(seen, {:argv, argv}) end)
    lint = pass("design.lint", scope: "design.lint")

    planner = fn
      "format", ["a.ex"] -> {:run, ["a.ex"]}
      "design.lint", _ -> :skip
    end

    results = Gates.run([format, lint], changed: ["a.ex"], planner: planner)

    assert Enum.map(results, & &1.status) == [:ok, :unaffected]
    assert_received {:argv, ["a.ex"]}
  end

  @tag subject: "Gatehouse.Gates/passed-earlier"
  test "a step passed earlier is not run again, and each result is handed on as it lands" do
    seen = self()
    compile = pass("compile", run: fn _ -> send(seen, :compiled) end)
    on_result = &send(seen, {:result, &1.step.name, &1.status})

    results =
      Gates.run([compile, ceiling(), pass("format")], passed: ["compile"], on_result: on_result)

    assert Enum.map(results, & &1.status) == [:earlier, :failed, :ok]
    refute_received :compiled
    assert_received {:result, "compile", :earlier}
    assert_received {:result, "design.lint", :failed}
    assert Gates.summary(results) =~ "passed earlier"
  end

  @tag subject: "Gatehouse.Gates/verification-fr-045-s1-summary"
  test "verification/FR-045/S1 the summary names each failed step's fix" do
    results = Gates.run([pass("compile"), ceiling(), gettext()])
    summary = Gates.summary(results)

    assert summary =~ ~r/design\.lint\s+FAILED.*edit the ceiling row/
    assert summary =~ ~r/gettext\s+FAILED.*run `mix gettext\.extract --merge`/
  end

  @tag subject: "Gatehouse.Gates/verification-fr-045-s2-step"
  test "verification/FR-045/S2 a step with no fix fails gates.check, named" do
    lists = lists()
    fixless = %{pass("lint.new") | fix: nil}
    lists = Map.update!(lists, :precommit, &(&1 ++ [fixless]))

    assert {:error, problems} = Gatehouse.Table.check(lists)
    assert "precommit step `lint.new` declares no fix" in problems
  end

  @tag subject: "testing/FR-939/S2"
  test "a push gate whose static step needs another static step fails gates.check, naming both" do
    static = [
      pass("compile"),
      pass("format", needs: ["compile"]),
      pass("audit", needs: ["compile"])
    ]

    stage = pass("test", needs: ["compile", "format", "audit", "prewarm"])
    edge = pass("prewarm", needs: ["compile", "audit"])
    lists = %{precommit: [pass("compile")], prepush: static ++ [edge, stage]}
    assert {:error, [problem]} = Gatehouse.Table.check(lists)
    assert problem =~ "prepush step `prewarm` needs `audit`"

    lists = %{lists | prepush: static ++ [%{edge | needs: ["compile"]}, stage]}
    assert Gatehouse.Table.check(lists) == :ok
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.Gates/verification-fr-045-s3-mix"
  test "verification/FR-045/S3 mix fix extracts gettext and leaves the ceiling file unchanged",
       %{tmp_dir: dir} do
    File.write!(Path.join(dir, "studio-surface.ceiling"), "lib/a.ex 51 7 0 0\n")

    gettext = %{gettext() | fix: {:run, "printf extracted > vocabulary.pot"}}
    results = Gates.run([pass("compile"), ceiling(), gettext])

    assert Gates.apply_fixes(results, cd: dir) == :ok

    assert File.read!(Path.join(dir, "vocabulary.pot")) == "extracted"
    assert File.read!(Path.join(dir, "studio-surface.ceiling")) == "lib/a.ex 51 7 0 0\n"
    assert_received {:mix_shell, :info, ["needs you: design.lint: edit " <> _]}
  end

  describe "verification/FR-911: a failed fix fails the run" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    @tag subject: "verification/FR-911/S1"
    test "verification/FR-911/S1 the other fixes still run and the failed one is named", %{
      tmp_dir: dir
    } do
      broken = %{gettext() | name: "broken", fix: {:run, "exit 3"}}
      good = %{gettext() | fix: {:run, "printf extracted > vocabulary.pot"}}
      results = Gates.run([pass("compile"), broken, good])

      assert Gates.apply_fixes(results, cd: dir) == {:error, ["exit 3"]}
      assert File.read!(Path.join(dir, "vocabulary.pot")) == "extracted"
      assert_received {:mix_shell, :error, ["exit 3 exited 3"]}
    end

    @tag subject: "verification/FR-911/S2"
    test "verification/FR-911/S2 every fix succeeding returns normally, and a dry run runs none",
         %{tmp_dir: dir} do
      good = %{gettext() | fix: {:run, "printf extracted > vocabulary.pot"}}
      results = Gates.run([pass("compile"), good])

      assert Gates.apply_fixes(results, cd: dir, dry_run: true) == :ok
      refute File.exists?(Path.join(dir, "vocabulary.pot"))
      assert Gates.apply_fixes(results, cd: dir) == :ok
    end
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.Gates/fixes-run-in-the-gate-env"
  test "a mechanical fix runs in the environment the gate ran in", %{tmp_dir: dir} do
    env = %{gettext() | fix: {:run, ~s(printf "$MIX_ENV" > env.txt)}}

    assert Gates.apply_fixes(Gates.run([env]), cd: dir) == :ok
    assert File.read!(Path.join(dir, "env.txt")) == to_string(Mix.env())
  end

  defmodule Declared do
    def cli, do: [preferred_envs: [precommit: :test]]
  end

  @tag subject: "Gatehouse.Gates/gate-tasks-rerun-in-the-declared-env"
  test "mix gatehouse.fix and gatehouse.step rerun in the environment the precommit alias declares" do
    assert Gates.gate_env(Declared, :dev) == :test
    assert Gates.gate_env(Declared, :test) == nil
    assert Gates.gate_env(__MODULE__, :dev) == nil
    assert Gates.gate_env(nil, :dev) == nil
  end

  # The overload rerun (`testing/FR-1349`) runs `mix gatehouse.step NAME --all`
  # by argv; a step named `proposal checks` reran as the step `proposal`.
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.Gates/gate-tasks-rerun-with-each-argument-whole"
  test "testing/FR-1349 a gate task reruns in the declared env with each argument whole",
       %{tmp_dir: dir} do
    argv = Path.join(dir, "argv")
    stub = Path.join(dir, "mix")
    File.write!(stub, "#!/bin/sh\nprintf '%s\\n' \"$MIX_ENV\" \"$@\" > '#{argv}'\n")
    File.chmod!(stub, 0o755)

    command = [stub, "gatehouse.step", "proposal checks", "--all"]
    assert Gates.rerun_in(command, [{"MIX_ENV", "test"}]) == 0
    assert File.read!(argv) == "test\ngatehouse.step\nproposal checks\n--all\n"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.Gates/rerun-streams-bytes-that-are-not-utf8"
  test "testing/FR-1349 a rerun line that is not whole UTF-8 is shown and the status kept",
       %{tmp_dir: dir} do
    stub = Path.join(dir, "mix")
    File.write!(stub, "#!/bin/sh\nprintf 'bad \\303\\377 line\\n'\nexit 3\n")
    File.chmod!(stub, 0o755)

    output =
      ExUnit.CaptureIO.capture_io([encoding: :latin1], fn ->
        assert Gates.rerun_in([stub, "gatehouse.step", "x"], []) == 3
      end)

    assert output == <<"bad ", 0xC3, 0xFF, " line\n">>
  end

  @tag subject: "Gatehouse.Gates/fix-plan-runs-each-mechanical"
  test "fix_plan runs each mechanical fix once, in order" do
    twice = %{gettext() | name: "gettext again"}
    results = Gates.run([pass("compile"), gettext(), ceiling(), twice])

    assert Gates.fix_plan(results) ==
             {["mix gettext.extract --merge"], [{"design.lint", {:edit, "the ceiling row"}}]}
  end

  @tag subject: "Gatehouse.Gates/verification-fr-046-s1-step"
  test "verification/FR-046/S1 an added step without a table row fails" do
    fixless = %{pass("lint.new") | fix: {:edit, " "}}
    added = Map.update!(lists(), :precommit, &(&1 ++ [fixless]))

    assert {:error, ["precommit step `lint.new` declares no fix"]} = Gatehouse.Table.check(added)
  end

  @tag subject: "Gatehouse.Gates/verification-fr-046-s3-step"
  test "verification/FR-046/S3 an added step is in the table with nothing to regenerate" do
    lists = lists()
    assert Gatehouse.Table.check(lists) == :ok
    refute Gatehouse.Table.table(lists) =~ "lint.new"

    added = Map.update!(lists, :precommit, &(&1 ++ [pass("lint.new")]))

    assert Gatehouse.Table.check(added) == :ok
    assert Gatehouse.Table.table(added) =~ "| `lint.new` |"
  end

  @tag subject: "Gatehouse.Gates/result-s-fix-text"
  test "a result's fix text" do
    assert Gates.fix_text({:run, "mix format"}) == "run `mix format`"
    assert Gates.fix_text({:edit, "a.ex:3"}) == "edit a.ex:3"
    assert %Result{status: :ok} = hd(Gates.run([pass("x")]))
  end

  defp repo do
    repo = Path.join(System.tmp_dir!(), "gates-tree-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(repo) end)
    File.mkdir_p!(repo)
    File.write!(Path.join(repo, ".gitignore"), "ignored.txt\n_build/\n")
    File.write!(Path.join(repo, "a.txt"), "a\n")
    git = &System.cmd("git", &1, cd: repo, stderr_to_stdout: true)

    for args <- [
          ~w(init -b main -q),
          ~w(add -A),
          ~w(-c user.email=t@t -c user.name=T commit -q -m a)
        ],
        do: {_, 0} = git.(args)

    {repo, git}
  end

  @tag subject: "Gatehouse.Gates/tree-hash"
  test "the tree hash counts untracked files, leaves ignored ones out and leaves the index alone" do
    {repo, git} = repo()
    clean = Gates.tree_hash(repo)
    File.write!(Path.join(repo, "ignored.txt"), "x\n")
    assert Gates.tree_hash(repo) == clean

    File.write!(Path.join(repo, "new.txt"), "n\n")
    {staged, 0} = git.(~w(diff --cached --stat))
    assert Gates.tree_hash(repo) != clean
    assert git.(~w(diff --cached --stat)) == {staged, 0}
    assert {"?? new.txt\n", 0} = git.(~w(status --porcelain))
  end

  @tag subject: "Gatehouse.Gates/ledger-keyed-on-tree-and-scope"
  test "a ledger skips a step passed on this tree, or on one its scope cannot see change" do
    {repo, _git} = repo()
    ledger = Path.join(repo, "_build/prepush.passed")
    steps = [pass("compile"), pass("whole"), pass("scoped", scope: "lint")]
    planner = fn "lint", paths -> if "lib.ex" in paths, do: {:run, []}, else: :skip end

    assert Enum.map(
             Gates.run_with_ledger(steps, ledger, root: repo, planner: planner),
             & &1.status
           ) ==
             [:ok, :ok, :ok]

    assert Enum.map(
             Gates.run_with_ledger(steps, ledger, root: repo, planner: planner),
             & &1.status
           ) ==
             [:ok, :earlier, :earlier]

    File.write!(Path.join(repo, "notes.md"), "n\n")

    assert Enum.map(
             Gates.run_with_ledger(steps, ledger, root: repo, planner: planner),
             & &1.status
           ) ==
             [:ok, :ok, :earlier]

    File.write!(Path.join(repo, "lib.ex"), "x\n")

    assert Enum.map(
             Gates.run_with_ledger(steps, ledger, root: repo, planner: planner),
             & &1.status
           ) ==
             [:ok, :ok, :ok]
  end

  # One run of `step_source` through `run_with_ledger/3` in `root`, in its own
  # VM under `actor`; prints the step's status.
  defp ledger_run(root, step_source, actor) do
    script = """
    Application.ensure_all_started(:mix)
    [result] = Gatehouse.Gates.run_with_ledger([#{step_source}], Path.join(#{inspect(root)}, "_build/x.passed"), root: #{inspect(root)})
    IO.puts("status=\#{result.status}")
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    {output, 0} =
      System.cmd("elixir", paths ++ ["-e", script], cd: root, env: [{"GATEHOUSE_ACTOR", actor}])

    [_, status] = Regex.run(~r/status=(\w+)/, output)
    status
  end

  @tag scenario: "testing/FR-1343/S7"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "an actor-judged step is keyed per actor, and gates.check names one that does not say so",
       %{tmp_dir: dir} do
    Gatehouse.GitFixture.repo!(dir, %{".gitignore" => "/_build/\n", "lib/a.ex" => "a\n"})
    marker = Path.join(dir, "_build/marker")
    File.mkdir_p!(Path.dirname(marker))

    source =
      "%Gatehouse.Step{name: \"judged\", actor: true, fix: {:edit, \"x\"}, run: fn _ -> File.write!(#{inspect(marker)}, \"ran\\n\", [:append]) end}"

    assert ledger_run(dir, source, nil) == "ok"
    assert ledger_run(dir, source, "agent") == "ok"
    assert ledger_run(dir, source, "agent") == "earlier"
    assert marker |> File.read!() |> String.split("\n", trim: true) |> length() == 2

    reads = pass("reads", check: Gatehouse.Readonly)
    readonly = %{Gatehouse.Steps.step(:readonly) | actor: false}

    assert {:error, problems} =
             Gatehouse.Table.check(%{precommit: [pass("compile"), reads, readonly]})

    assert "precommit step `reads` calls `Gatehouse.Actor` in Gatehouse.Readonly and declares no `actor: true`" in problems

    assert Enum.any?(problems, &(&1 =~ "step `readonly` calls `Gatehouse.Actor`"))

    assert Gatehouse.Table.check(%{
             precommit: [pass("compile"), %{reads | actor: true}, Gatehouse.Steps.step(:readonly)]
           }) == :ok
  end

  defp timed_out(call),
    do: exit({:timeout, {:gen_server, :call, [call, {:set_env, [ash: []]}, 5000]}})

  defp counted do
    counter = :counters.new(1, [])
    fn -> :counters.add(counter, 1, 1) && :counters.get(counter, 1) end
  end

  @tag scenario: "gates/FR-033/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a slow controller costs one rerun, and the ledger row says so", %{tmp_dir: tmp} do
    Gatehouse.GitFixture.repo!(tmp, %{"a" => "a\n"})
    next = counted()

    step =
      pass("pubsub_check",
        run: fn _ -> if next.() == 1, do: timed_out(:application_controller), else: :ok end
      )

    assert [%{status: :ok} = result] = Gates.run([step])
    assert next.() == 3

    assert_received {:mix_shell, :error,
                     ["environment: pubsub_check exited on a timed-out call" <> _]}

    Gatehouse.Catches.record(tmp, "precommit", [result])
    [row] = tmp |> Gatehouse.Catches.path() |> File.read!() |> String.split("\n", trim: true)

    assert [_, "precommit", "pubsub_check", "ok", _, _, "reran after :application_controller"] =
             String.split(row, "\t")
  end

  @tag scenario: "gates/FR-033/S2"
  test "two timeouts fail the step with the second run's message" do
    next = counted()

    step =
      pass("pubsub_check",
        run: fn _ ->
          n = next.()

          exit(
            {:timeout,
             {:gen_server, :call, [:application_controller, {:set_env, [run: n]}, 5000]}}
          )
        end
      )

    assert [%{status: :failed} = result] = Gates.run([step])
    assert result.message =~ "run: 2"
    assert next.() == 3
  end

  @tag scenario: "gates/FR-033/S3"
  test "a timeout on another process is not rerun" do
    next = counted()

    step =
      pass("slow", run: fn _ -> next.() && timed_out(:some_other_server) end)

    assert [%{status: :failed}] = Gates.run([step])
    assert next.() == 2
  end

  defp stalled_host(tmp) do
    File.mkdir_p!(Path.join(tmp, "pressure"))
    File.write!(Path.join(tmp, "pressure/memory"), "some avg10=0 avg60=97.00 total=1\n")
    Gatehouse.Config.put_scoped(:proc, tmp)
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "on a stalled host a timed-out call is run again, and twice is the host's", %{tmp_dir: tmp} do
    stalled_host(tmp)
    once = counted()

    step =
      pass("credo",
        run: fn _ -> if once.() == 1, do: timed_out(Credo.CLI.Output.Shell), else: :ok end
      )

    assert [%{status: :ok}] = Gates.run([step])

    twice = counted()
    step = pass("credo", run: fn _ -> twice.() && timed_out(Credo.CLI.Output.Shell) end)

    assert [%{status: :environment, kind: :host}] = Gates.run([step])
    assert twice.() == 3
  end

  test "a raced step runs its Mix task again and takes the second run's outcome" do
    runs = :counters.new(1, [])
    :persistent_term.put(Mix.Tasks.Gatehouse.GatesTest.Raced, runs)
    step = pass("raced", run: Gatehouse.Steps.task("gatehouse.gates_test.raced"))

    assert [%{status: :failed, message: message}] = Gates.run([step])
    assert message =~ "second run"
    assert :counters.get(runs, 1) == 2
  end

  test "a step that ran nothing fails, saying so" do
    assert [%{status: :failed, message: "the step ran nothing"}] =
             Gates.run([pass("idle", run: fn _ -> :noop end)])
  end
end

defmodule Mix.Tasks.Gatehouse.GatesTest.Raced do
  @moduledoc "Fails its first run with a build race and its second with its own fault."
  use Mix.Task

  @impl true
  def run(_argv) do
    runs = :persistent_term.get(__MODULE__)
    :counters.add(runs, 1, 1)

    if :counters.get(runs, 1) == 1,
      do:
        raise(File.Error,
          reason: :enoent,
          action: "write to file",
          path: "/w/_build/dev/lib/app/consolidated/Elixir.Enumerable.beam.1"
        ),
      else: Mix.raise("the second run failed")
  end
end
