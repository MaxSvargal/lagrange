defmodule Lagrange.Loop.PreflightTest do
  # protects: the loop refuses a start that cannot finish before any coder
  # turn: a forbidden variable named without its value; a red base is no
  # reason to refuse.
  # protects: coding-loop/FR-315 the preflight validates the change at the start commit.
  # protects: a schema `openspec/schemas` links to elsewhere in the base resolves in the extract.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Log

  @pre [validate: &__MODULE__.valid/2]

  def valid(_root, _change), do: :ok

  @tag scenario: "coding-loop/FR-021/S1"
  test "a forbidden variable is named, never its value, and no coder turn runs", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: ~s([forbidden_env: ["PROD_*"]]))

    env = %{"PROD_DATABASE_URL" => "ecto://secret-value@prod", "HOME" => "/home/x"}

    {{:refused, [reason]}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: env)

    assert reason =~ "PROD_DATABASE_URL"
    refute reason =~ "secret-value"
    assert ScriptedAgent.requests(script) == []
    {:ok, log} = Log.text(root)
    assert log =~ "refused_start"
    refute log =~ "secret-value"
  end

  @tag scenario: "coding-loop/FR-021/S2"
  test "a red base is not graded before the first turn and refuses nothing", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/old.ex" => "RED"})
    base = git!(root, ["rev-parse", "main^{tree}"])

    {{:ok, _, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert [_ | _] = ScriptedAgent.requests(script)
    refute_received {:check, "prepush", _, ^base}
  end

  @tag scenario: "coding-loop/FR-021/S3"
  test "a critical change whose finish names no mutation run refuses", %{dir: dir} do
    change = %{tasks: tasks(["1.1 One"]), radius: "critical"}

    root =
      repo!(dir, %{"c" => change},
        config: ~s([finish: [critical: ["mix gatehouse.openspec.check"]]])
      )

    {{:refused, [reason]}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert reason =~ "finish: [critical:]"
    assert reason =~ "gatehouse.mutate"
    assert ScriptedAgent.requests(script) == []

    with_mutants =
      repo!(Path.join(dir, "b"), %{"c" => change},
        config: ~s([finish: [critical: ["mix gatehouse.mutate --diff"]]])
      )

    {{:ok, :converged, _}, _} =
      run_loop(with_mutants, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})
  end

  @proposal "## Why\n\nA reason that is long enough to pass the validation of a proposal.\n\n## What Changes\n\n- Adds a level.\n"
  @valid "## ADDED Requirements\n\n### Requirement: A level\n\nThe app SHALL keep a level.\n\n#### Scenario: a level\n- **WHEN** an item is saved\n- **THEN** the level is kept\n"
  @openspec_cli if System.find_executable("openspec"), do: false, else: "openspec is not on PATH"

  defp preflight(root) do
    Lagrange.Loop.Preflight.run(
      %{
        root: root,
        changes: ["c"],
        base: "main",
        config: Lagrange.Loop.Config.load(root),
        env: %{}
      },
      database: fn -> :ok end
    )
  end

  defp leftovers,
    do: Path.wildcard(Path.join(System.tmp_dir!(), "loop-preflight-*"))

  @tag scenario: "coding-loop/FR-315/S1"
  @tag skip: @openspec_cli
  test "a lagging checkout does not refuse a change", %{dir: dir} do
    root = repo!(dir, %{})
    old = git!(root, ["rev-parse", "HEAD"])
    write!(root, "openspec/changes/c/proposal.md", @proposal)
    write!(root, "openspec/changes/c/specs/x/spec.md", @valid)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c"])
    git!(root, ["checkout", "-q", "--detach", old])
    status = git!(root, ["status", "--porcelain"])

    assert preflight(root) == []
    assert git!(root, ["rev-parse", "HEAD"]) == old
    assert git!(root, ["status", "--porcelain"]) == status
  end

  @tag scenario: "coding-loop/FR-315/S2"
  @tag skip: @openspec_cli
  test "a checkout does not admit a change the base breaks", %{dir: dir} do
    root = repo!(dir, %{})
    write!(root, "openspec/changes/c/proposal.md", @proposal)
    write!(root, "openspec/changes/c/specs/x/spec.md", @valid)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c"])
    good = git!(root, ["rev-parse", "HEAD"])

    write!(
      root,
      "openspec/changes/c/specs/x/spec.md",
      "## ADDED Requirements\n\n### Requirement: A level\n\nNo scenario.\n"
    )

    git!(root, ["commit", "-q", "-am", "c: break"])
    git!(root, ["checkout", "-q", "--detach", good])
    before = leftovers()

    assert [reason] = preflight(root)
    assert reason =~ "c fails openspec validate --strict"
    assert leftovers() -- before == []
  end

  @minimal Path.expand(
             "../../../../gatehouse_openspec/priv/openspec/schemas/lagrange-minimal",
             __DIR__
           )

  @tag skip: @openspec_cli
  test "a schema that openspec/schemas links to elsewhere in the base resolves in the extract",
       %{dir: dir} do
    root = repo!(dir, %{})
    schema = Path.join(root, "tools/schemas/fixture-minimal")
    File.mkdir_p!(schema)
    File.cp_r!(Path.join(@minimal, "templates"), Path.join(schema, "templates"))

    File.write!(
      Path.join(schema, "schema.yaml"),
      @minimal
      |> Path.join("schema.yaml")
      |> File.read!()
      |> String.replace("name: lagrange-minimal", "name: fixture-minimal")
    )

    write!(
      root,
      "openspec/changes/c/.openspec.yaml",
      "schema: fixture-minimal\nskip_specs: true\n"
    )

    File.ln_s!("../tools/schemas", Path.join(root, "openspec/schemas"))
    write!(root, "openspec/changes/c/proposal.md", @proposal)

    write!(
      root,
      "openspec/changes/c/tasks.md",
      "## 1. Work\n\n- [ ] 1.1 Do it. Verify: a test.\n"
    )

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c"])
    assert git!(root, ["ls-tree", "HEAD", "openspec/schemas"]) =~ "120000"

    assert preflight(root) == []
  end
end
