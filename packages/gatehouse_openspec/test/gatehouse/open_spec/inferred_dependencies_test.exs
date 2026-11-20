defmodule Gatehouse.OpenSpec.InferredDependenciesTest do
  # protects: a module an open change uses and another open contract adds is reachable through depends_on (verification/FR-1022)
  use ExUnit.Case, async: false

  # Sync: node_cwd and GATEHOUSE_ACTOR -- the status task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{InferredDependencies, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @a_yaml "schema: lagrange\nstatus: approved\n# kept as written\ndepends_on: []\nstream: loop\nblast_radius: contained\n"

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    actor = System.get_env("GATEHOUSE_ACTOR")
    File.cd!(root)

    on_exit(fn ->
      File.cd!(cwd)

      if actor,
        do: System.put_env("GATEHOUSE_ACTOR", actor),
        else: System.delete_env("GATEHOUSE_ACTOR")
    end)

    System.delete_env("GATEHOUSE_ACTOR")
    config(root, sources: ["lib"])
    %{root: root}
  end

  defp open(root, id, yaml, files \\ %{}) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    for {file, body} <- files, do: put(root, "openspec/changes/#{id}/#{file}", body)
  end

  defp adds(modules, operation \\ "added") do
    "status: draft\nresources:\n" <>
      Enum.map_join(modules, "", &"  - module: #{&1}\n    operation: #{operation}\n") <>
      "scenarios: []\n"
  end

  defp findings(root, actor) do
    settings = Gatehouse.OpenSpec.settings(root)
    InferredDependencies.findings(Tree.load(root, settings), settings, actor)
  end

  defp status_task(argv),
    do: capture_io(fn -> Mix.Task.rerun("gatehouse.openspec.status", argv) end)

  defp yaml(root, id), do: File.read!(Path.join(root, "openspec/changes/#{id}/.openspec.yaml"))

  @tag scenario: "verification/FR-1022/S1"
  test "verification/FR-1022/S1 a missing dependency warns, blocks an agent, and --fix adds it alone",
       %{root: root} do
    open(root, "B", "status: approved\n", %{"contract.yaml" => adds(["App.Ledger"])})
    open(root, "A", @a_yaml, %{"tasks.md" => "- [ ] 1.1 Post through `App.Ledger.post/2`\n"})

    assert [%{advisory: true, rule: "inferred dependency", file: file, message: message}] =
             findings(root, :person)

    assert file == "openspec/changes/A/.openspec.yaml"
    assert message =~ "A uses `App.Ledger`"
    assert message =~ "B's contract adds"
    assert [%{advisory: false}] = findings(root, :agent)

    assert status_task([]) =~ "warning: A uses `App.Ledger`"

    System.put_env("GATEHOUSE_ACTOR", "agent")
    error = assert_raise Mix.Error, fn -> status_task([]) end
    assert error.message =~ "A uses `App.Ledger`"
    assert error.message =~ "fix: run `mix gatehouse.openspec.status --fix`"
    System.delete_env("GATEHOUSE_ACTOR")

    assert status_task(["--fix"]) =~ "added A -> B"
    assert yaml(root, "A") == String.replace(@a_yaml, "depends_on: []", "depends_on: [B]")
    assert findings(root, :agent) == []
  end

  @tag scenario: "verification/FR-1022/S1"
  test "verification/FR-1022/S1 a contract destination is a use, a fenced mention is not",
       %{root: root} do
    open(root, "B", "status: approved\n", %{"contract.yaml" => adds(["App.Ledger", "App.Book"])})

    open(root, "A", "status: approved\n", %{
      "design.md" => "An example:\n\n```elixir\nApp.Book.open()\n`App.Book`\n```\n",
      "contract.yaml" =>
        "status: draft\nresources:\n  - module: App.Shop\n    operation: added\n" <>
          "    relationships:\n      - {name: ledger, type: belongs_to, destination: App.Ledger}\n"
    })

    assert [%{message: message}] = findings(root, :person)
    assert message =~ "A uses `App.Ledger`"
  end

  @tag scenario: "verification/FR-1022/S2"
  test "verification/FR-1022/S2 an adder reached through another change is enough", %{root: root} do
    open(root, "B", "status: approved\n", %{"contract.yaml" => adds(["App.Ledger"])})
    open(root, "C", "status: approved\ndepends_on: [B]\n")

    open(root, "A", "status: approved\ndepends_on: [C]\n", %{
      "proposal.md" => "A reads `App.Ledger`.\n"
    })

    assert findings(root, :agent) == []
  end

  @tag scenario: "verification/FR-1022/S3"
  test "verification/FR-1022/S3 a module the tree defines needs no dependency", %{root: root} do
    put(root, "lib/accounts.ex", "defmodule App.Accounts do\nend\n")

    open(root, "B", "status: approved\n", %{"contract.yaml" => adds(["App.Accounts"], "modified")})

    open(root, "C", "status: approved\n", %{"contract.yaml" => adds(["App.Accounts"])})
    open(root, "A", "status: approved\n", %{"tasks.md" => "- [ ] 1.1 Use `App.Accounts`\n"})

    assert findings(root, :agent) == []
  end

  @tag scenario: "verification/FR-1022/S4"
  test "verification/FR-1022/S4 two adders are reported and --fix adds no dependency",
       %{root: root} do
    open(root, "B", "status: approved\n", %{"contract.yaml" => adds(["App.Ledger"])})
    open(root, "C", "status: approved\n", %{"contract.yaml" => adds(["App.Ledger"])})
    open(root, "A", @a_yaml, %{"tasks.md" => "- [ ] 1.1 Use `App.Ledger`\n"})

    assert [%{message: message}] = findings(root, :person)
    assert message =~ "`App.Ledger` is added by the contracts of B and C"

    status_task(["--fix"])
    assert yaml(root, "A") == @a_yaml
  end

  @tag scenario: "verification/FR-1022/S5"
  test "verification/FR-1022/S5 a module defined only as a run of another's segments is not defined",
       %{root: root} do
    put(root, "lib/y.ex", "defmodule X.App.Ledger.Y do\nend\n")
    open(root, "B", "status: approved\n", %{"contract.yaml" => adds(["App.Ledger"])})
    open(root, "A", "status: approved\n", %{"tasks.md" => "- [ ] 1.1 Use `App.Ledger`\n"})

    assert [%{message: message}] = findings(root, :person)
    assert message =~ "A uses `App.Ledger`"
    assert message =~ "B's contract adds"
  end

  @tag scenario: "verification/FR-1022/S6"
  test "verification/FR-1022/S6 --fix adds nothing that would close a cycle", %{root: root} do
    open(root, "B", "status: approved\ndepends_on: [A]\n", %{
      "contract.yaml" => adds(["App.Ledger"]),
      "proposal.md" => "B posts what A builds.\n"
    })

    open(root, "A", @a_yaml, %{"tasks.md" => "- [ ] 1.1 Use `App.Ledger`\n"})

    out = status_task(["--fix"])
    assert out =~ "not added A -> B"
    assert yaml(root, "A") == @a_yaml

    assert [%{message: message}] = findings(root, :person)
    assert message =~ "a dependency cycle: A depends on B, B depends on A"
  end

  @tag scenario: "verification/FR-1022/S6"
  test "verification/FR-1022/S6 two fixes in one run never close a cycle between them",
       %{root: root} do
    open(root, "A", "status: approved\n", %{
      "contract.yaml" => adds(["App.Shop"]),
      "tasks.md" => "- [ ] 1.1 Use `App.Ledger`\n"
    })

    open(root, "B", "status: approved\n", %{
      "contract.yaml" => adds(["App.Ledger"]),
      "tasks.md" => "- [ ] 1.1 Use `App.Shop`\n"
    })

    out = status_task(["--fix"])
    assert out =~ "added A -> B"
    assert out =~ "not added B -> A"
    assert yaml(root, "A") =~ "depends_on: [B]"
    refute yaml(root, "B") =~ "depends_on"
  end
end
