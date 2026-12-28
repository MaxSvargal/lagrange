# protects: coding-loop/FR-1541 a rerun of a parked finish lands the archived work its branch holds
defmodule Lagrange.Loop.FinishRerunTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.{Loop, LoopMove}
  alias Lagrange.Loop.Stand.ScriptedAgent

  @req "x/FR-#{300 + 2}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @keyed """
  defmodule CTest do
    use ExUnit.Case

    @tag scenario: "#{@req}/S1"
    test "kept", do: assert(true)
  end
  """

  defp fixture(dir) do
    ticked = String.replace(tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]), "- [ ]", "- [x]")
    change = planned("status: approved\n", %{tasks: ticked, spec: @spec_text})

    repo!(dir, %{"c" => change},
      config: "[models: [coder: \"opus\", fallback: \"sonnet\"], finish_repairs: 0]",
      files: %{"lib/c1.ex" => "ok\n", "test/c_test.exs" => @keyed}
    )
  end

  defp check_red_while(flag) do
    fn wt, gate, _base, _opts ->
      c = check(wt)

      archived? = Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c")) != []

      if gate == "prepush" and archived? and File.exists?(flag) do
        red = %{step: "test", file: nil, line: nil, message: "the landing gate is red", fix: nil}
        findings = [red | c.findings]
        %{c | findings: findings, passed: false, failing: Enum.map(findings, & &1.step)}
      else
        c
      end
    end
  end

  @tag scenario: "coding-loop/FR-1541/S1"
  test "coding-loop/FR-1541/S1 a rerun of a parked finish lands the archived branch",
       %{dir: dir} do
    root = fixture(dir)
    head = git!(root, ["rev-parse", "main"])
    flag = Path.join(dir, "red")
    File.write!(flag, "")

    {{:ok, :waiting, parked}, _script} =
      run_loop(root, ["c"], [], review: [verdict("pass")], check: check_red_while(flag))

    assert [_] = events(parked, "archived")
    assert [_] = events(parked, "finish_parked")
    assert events(parked, "landed") == []
    assert git!(root, ["rev-parse", "main"]) == head

    LoopMove.finish(Ash.get!(Loop, parked.id), :stopped)
    File.rm!(flag)

    {{:ok, :converged, again}, script} =
      run_loop(root, ["c"], [],
        review: [verdict("pass")],
        check: check_red_while(flag),
        from: String.slice(parked.id, 0, 8)
      )

    assert ScriptedAgent.requests(script) == []
    assert [_] = events(again, "finish_rerun")
    assert [_] = events(again, "landed")
    refute git!(root, ["rev-parse", "main"]) == head
    assert Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")) != []
  end

  defp known(dir, change) do
    if File.dir?(Path.join(dir, "openspec/changes/#{change}")),
      do: :ok,
      else: {:error, "#{change} fails openspec validate --strict: Unknown item"}
  end

  @tag scenario: "coding-loop/FR-12299/S1"
  test "coding-loop/FR-12299/S1 the start checks pass a change its branch archived and its landing goes on the moved base",
       %{dir: dir} do
    root = fixture(dir)
    flag = Path.join(dir, "red")
    File.write!(flag, "")

    {{:ok, :waiting, parked}, _script} =
      run_loop(root, ["c"], [], review: [verdict("pass")], check: check_red_while(flag))

    LoopMove.finish(Ash.get!(Loop, parked.id), :stopped)
    File.rm!(flag)
    write!(root, "lib/other.ex", "ok\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "base moved"])

    {{:ok, :converged, again}, script} =
      run_loop(root, ["c"], [],
        review: [verdict("pass")],
        check: check_red_while(flag),
        preflight: [validate: &known/2],
        env: %{},
        from: String.slice(parked.id, 0, 8)
      )

    assert ScriptedAgent.requests(script) == []
    assert [_] = events(again, "landed")

    assert git!(root, ["ls-tree", "-r", "--name-only", "main"]) =~
             ~r{openspec/changes/archive/\S*-c/}

    assert git!(root, ["ls-tree", "-r", "--name-only", "main"]) =~ "lib/other.ex"
  end

  @tag scenario: "coding-loop/FR-12299/S2"
  test "coding-loop/FR-12299/S2 a change its branch neither holds nor archived is still refused", %{
    dir: dir
  } do
    root = fixture(dir)
    git!(root, ["switch", "-q", "-c", "loop/c/gone"])
    git!(root, ["rm", "-rq", "openspec/changes/c"])
    git!(root, ["commit", "-q", "-m", "c removed"])
    git!(root, ["switch", "-q", "main"])

    {{:refused, reasons}, _script} =
      run_loop(root, ["c"], [],
        preflight: [validate: &known/2],
        env: %{},
        from: %{"c" => "loop/c/gone"}
      )

    assert Enum.any?(reasons, &(&1 =~ "Unknown item"))
  end
end
