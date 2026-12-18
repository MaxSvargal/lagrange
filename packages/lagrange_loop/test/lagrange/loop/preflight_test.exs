defmodule Lagrange.Loop.PreflightTest do
  # protects: the loop refuses a start that cannot finish before any coder
  # turn: a forbidden variable named without its value; a red base is no
  # reason to refuse.
  # protects: coding-loop/FR-315 the preflight validates the change at the start commit.
  # protects: coding-loop/FR-386 the extract resolves in-repository links, never outside ones, and a refusal names its first finding on line one.
  # protects: coding-loop/FR-1951 a change on a shipped schema validates when the product's schemas link is untracked.
  # protects: a schema `openspec/schemas` links to elsewhere in the base resolves in the extract.
  # protects: coding-loop/FR-471/S3 to S5 the start checks the agent's sign-in for each account.
  use Lagrange.Loop.Case, async: true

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

  @tag scenario: "coding-loop/FR-10183/S1"
  test "a critical change whose finish names no mutation run starts with one notice", %{dir: dir} do
    change = %{tasks: tasks(["1.1 One"]), radius: "critical"}

    root =
      repo!(dir, %{"c" => change},
        config: ~s([finish: [critical: ["mix gatehouse.openspec.check"]]])
      )

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert [_ | _] = ScriptedAgent.requests(script)

    assert [%{kind: "notice", addressee: "orchestrator", reason: reason}] =
             for(i <- Lagrange.Loop.Inbox.items(root), i.key == "preflight:mutate:c", do: i)

    assert reason =~ "finish: [critical:]"
    assert reason =~ "gatehouse.mutate"

    with_mutants =
      repo!(Path.join(dir, "b"), %{"c" => change},
        config: ~s([finish: [critical: ["mix gatehouse.mutate --diff"]]])
      )

    {{:ok, :converged, _}, _} =
      run_loop(with_mutants, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert for(i <- Lagrange.Loop.Inbox.items(with_mutants), i.key == "preflight:mutate:c", do: i) ==
             []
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

  defp leftovers(root),
    do:
      Path.wildcard(
        Path.join(System.tmp_dir!(), "loop-preflight-#{System.pid()}-#{:erlang.phash2(root)}-*")
      )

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
    before = leftovers(root)

    assert [reason] = preflight(root)
    assert reason =~ "c fails openspec validate --strict"
    assert leftovers(root) -- before == []
  end

  @schema "name: linked-flow\nversion: 1\ndescription: A flow behind a link.\nartifacts:\n  - id: proposal\n    generates: proposal.md\n    description: Why\n    template: proposal.md\n    instruction: Write it.\n    requires: []\n"

  # A mode-120000 tree entry, written to the index without a link on disk.
  defp link!(root, path, target) do
    blob = Path.join(Path.dirname(root), "link-target")
    File.write!(blob, target)
    sha = git!(root, ["hash-object", "-w", blob])
    git!(root, ["update-index", "--add", "--cacheinfo", "120000,#{sha},#{path}"])
  end

  defp linked_repo(dir, link_target, schema_dir) do
    root = repo!(dir, %{})
    write!(root, schema_dir <> "/linked-flow/schema.yaml", @schema)
    write!(root, schema_dir <> "/templates/proposal.md", "## Why\n")
    write!(root, "openspec/changes/c/.openspec.yaml", "schema: linked-flow\nskip_specs: true\n")
    write!(root, "openspec/changes/c/proposal.md", @proposal)
    git!(root, ["add", "-A"])
    link!(root, "openspec/schemas", link_target)
    git!(root, ["commit", "-q", "-m", "linked"])
    root
  end

  @tag scenario: "coding-loop/FR-386/S1"
  @tag skip: @openspec_cli
  test "a schema behind a link inside the repository validates in the extract", %{dir: dir} do
    root = linked_repo(dir, "../tools/schemas", "tools/schemas")

    assert preflight(root) == []
  end

  @tag scenario: "coding-loop/FR-1951/S1"
  @tag skip: @openspec_cli
  test "a change on a shipped schema validates with no schemas in the repository", %{dir: dir} do
    root = repo!(dir, %{})

    write!(
      root,
      "openspec/changes/c/.openspec.yaml",
      "schema: lagrange-minimal\nskip_specs: true\n"
    )

    write!(root, "openspec/changes/c/proposal.md", @proposal)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c"])

    assert preflight(root) == []
  end

  @tag scenario: "coding-loop/FR-386/S2"
  test "a link that points outside the repository is not followed", %{dir: dir} do
    outside = Path.join(dir, "outside")
    write!(outside, "secret.txt", "outside the repository")
    root = linked_repo(Path.join(dir, "r"), outside, "tools/schemas")

    seen = self()

    validate = fn extract, _change ->
      send(seen, {:extract, Path.wildcard(Path.join(extract, "**/*"), match_dot: true)})
      :ok
    end

    Lagrange.Loop.Preflight.run(
      %{
        root: root,
        changes: ["c"],
        base: "main",
        config: Lagrange.Loop.Config.load(root),
        env: %{}
      },
      database: fn -> :ok end,
      validate: validate
    )

    assert_received {:extract, files}
    refute Enum.any?(files, &(&1 =~ "secret.txt"))
  end

  @tag scenario: "coding-loop/FR-386/S3"
  @tag skip: @openspec_cli
  test "a refusal carries its first finding on its first line", %{dir: dir} do
    root = repo!(dir, %{})
    write!(root, "openspec/changes/c/proposal.md", @proposal)

    write!(
      root,
      "openspec/changes/c/specs/x/spec.md",
      "## ADDED Requirements\n\n### Requirement: A\n\nNo scenario.\n"
    )

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c"])

    assert [reason] = preflight(root)
    [first | _] = String.split(reason, "\n")
    assert first =~ ~r/^c fails openspec validate --strict: \S/
  end

  @minimal Path.expand(
             "../../../../gatehouse_openspec/priv/openspec/schemas/lagrange-minimal",
             __DIR__
           )

  @tag scenario: "coding-loop/FR-386/S1"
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

  # A scripted coder whose sign-in check answers `auth` for an account's config dir.
  defp signing(steps, auth) do
    script = ScriptedAgent.start(steps)

    status = fn env ->
      Map.get(auth, Enum.find_value(env, fn {k, v} -> k == "CLAUDE_CONFIG_DIR" && v end), :ok)
    end

    {script, [script: script, auth: status]}
  end

  defp turn_dirs(script) do
    script
    |> ScriptedAgent.requests()
    |> Enum.map(fn r ->
      Enum.find_value(r.env, fn {k, v} -> k == "CLAUDE_CONFIG_DIR" && v end)
    end)
    |> Enum.uniq()
  end

  defp accounts!(dir, names) do
    path = Path.join(dir, "loop_host.exs")
    accounts = for name <- names, do: [name: name, dir: Path.join(dir, name)]
    File.write!(path, inspect(root: Path.join(dir, "host_root"), accounts: accounts))
    {:ok, profile} = Lagrange.Loop.HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  @tag scenario: "coding-loop/FR-471/S3"
  test "a signed-out account refuses the start loudly", %{dir: dir} do
    loop_dir = Path.join(dir, "srv-loop-claude")

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[config_dir: #{inspect(loop_dir)}]"
      )

    {script, agent_opts} =
      signing([%{write: %{"lib/a.ex" => "a"}}], %{
        loop_dir => {:error, Lagrange.Loop.Agent.Cli.not_signed_in()}
      })

    {{:refused, [reason]}, _} =
      run_loop(root, ["c"], [], preflight: @pre, env: %{}, agent_opts: agent_opts)

    assert reason =~ loop_dir
    assert reason =~ "loggedIn: false"
    assert reason =~ "CLAUDE_CONFIG_DIR=#{loop_dir} claude /login"
    assert ScriptedAgent.requests(script) == []
    assert Lagrange.Loop.Inbox.waiting(root) == []
  end

  @tag scenario: "coding-loop/FR-471/S4"
  test "one signed-in account is enough", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})
    profile = accounts!(dir, ["a", "b"])

    {script, agent_opts} =
      signing([%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}], %{
        Path.join(dir, "a") => {:error, Lagrange.Loop.Agent.Cli.not_signed_in()}
      })

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [],
        preflight: @pre,
        env: %{},
        agent_opts: agent_opts,
        profile: profile
      )

    [started] = events(loop, "loop_started")

    assert %{"account" => "a", "dir" => Path.join(dir, "a"), "status" => "signed out"} in started.data[
             "sign_in"
           ]

    refute Enum.any?(started.data["sign_in"], &(&1["account"] == "b"))
    assert turn_dirs(script) == [Path.join(dir, "b")]
  end

  @tag scenario: "coding-loop/FR-471/S5"
  test "an agent that cannot report sign-in does not block", %{dir: dir} do
    loop_dir = Path.join(dir, "srv-loop-claude")

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[config_dir: #{inspect(loop_dir)}]"
      )

    {script, agent_opts} = signing([%{write: %{"lib/a.ex" => "a"}}], %{loop_dir => :unknown})

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [], preflight: @pre, env: %{}, agent_opts: agent_opts)

    [started] = events(loop, "loop_started")

    assert started.data["sign_in"] == [
             %{"account" => "default", "dir" => loop_dir, "status" => "unknown"}
           ]

    assert [_ | _] = ScriptedAgent.requests(script)
  end
end
