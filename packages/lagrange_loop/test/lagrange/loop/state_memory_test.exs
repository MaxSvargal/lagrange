defmodule Lagrange.Loop.StateMemoryTest do
  # protects: coding-loop/FR-231 memory keeps a person's preferences, and
  # its project facts are listed with their homes from front matter alone.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator

  @marker "BODY-MARKER-4K"

  defp fixture(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    root = File.cd!(root, fn -> File.cwd!() end)
    {:ok, _} = Orchestrator.put(root, "lane", "pricing-lane", "lane/pricing-lane", person: "ann")
    root
  end

  defp memory!(dir, files) do
    memory = Path.join(dir, "memory")
    File.mkdir_p!(memory)

    for {name, type, body} <- files do
      File.write!(
        Path.join(memory, name <> ".md"),
        "---\nname: #{name}\ndescription: one line\nmetadata:\n  type: #{type}\n---\n\n#{body}\n"
      )
    end

    memory
  end

  defp snapshot(memory),
    do: for(f <- Path.wildcard(Path.join(memory, "*")), into: %{}, do: {f, File.read!(f)})

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  @tag scenario: "coding-loop/FR-231/S1"
  test "project facts are listed with a home", %{dir: dir} do
    root = fixture(dir)

    memory =
      memory!(dir, [
        {"terse-replies", "feedback", "keep replies short"},
        {"role", "user", "the operator"},
        {"pricing-lane-status", "project", "waits on the review"},
        {"deploy-window", "project", "deploys after six"}
      ])

    before = snapshot(memory)
    out = loop!(root, ["state", "memory", "--dir", memory])

    assert out =~ "stay terse-replies (feedback)"
    assert out =~ "stay role (user)"

    assert out =~
             "move pricing-lane-status -> ledger plan: mix lagrange.loop ledger put plan pricing-lane TEXT"

    assert out =~
             "move deploy-window -> ledger decision: mix lagrange.loop ledger put decision deploy-window"

    assert snapshot(memory) == before
  end

  @tag scenario: "coding-loop/FR-231/S2"
  test "nothing but the front matter is read", %{dir: dir} do
    root = fixture(dir)

    memory =
      memory!(dir, [
        {"role", "user", "#{@marker}\ntype: #{@marker}"},
        {"deploy-window", "project", "#{@marker} pricing-lane\n  type: #{@marker}"}
      ])

    out = loop!(root, ["state", "memory", "--dir", memory])

    refute out =~ @marker
    assert out =~ "stay role (user)"
    assert out =~ "move deploy-window -> ledger decision"
  end
end
