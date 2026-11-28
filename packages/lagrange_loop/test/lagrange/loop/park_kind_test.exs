defmodule Lagrange.Loop.ParkKindTest do
  # protects: coding-loop/FR-792, a park names its machine kind on the run
  # and on its stream `ask` row, from the runner's own facts.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  @scr "openspec/changes/c/scr/001-the-contract-is-wrong.md"

  setup %{dir: dir} do
    stream = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(Path.dirname(stream))
    {:ok, stream: stream}
  end

  defp ask_row(stream, run) do
    assert [row] =
             stream
             |> File.read!()
             |> String.split("\n", trim: true)
             |> Enum.map(&JSON.decode!/1)
             |> Enum.filter(&(&1["row"] == "ask" and &1["run"] == run.id))

    row
  end

  defp parked(loop), do: Enum.find(runs(loop), &(&1.state == :waiting))

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
  end

  defp root!(dir, name) do
    repo!(Path.join(dir, name), %{
      "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
    })
  end

  @tag scenario: "coding-loop/FR-792/S1"
  test "each machine park carries its kind", %{dir: dir, stream: stream} do
    harness = root!(dir, "harness")
    gate = Path.join(dir, "gate.sh")

    File.write!(gate, """
    #!/bin/sh
    if grep -rq BROKEN lib 2>/dev/null; then
      exit 1
    fi
    echo '{"name":"format","status":"ok","findings":[]}'
    """)

    File.chmod!(gate, 0o755)

    {{:ok, :waiting, loop}, _} =
      run_loop(harness, ["c"], [%{write: %{"lib/a.ex" => "BROKEN"}}],
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end
      )

    run = parked(loop)
    assert run.ask =~ "a harness fault (harness)"
    assert run.kind == "harness"
    assert ask_row(stream, run)["kind"] == "harness"

    moved = root!(dir, "moved")

    {{:ok, :waiting, loop}, _} =
      run_loop(moved, ["c"], [
        %{
          write: %{"lib/app.ex" => "loop side\n"},
          run: fn _ -> land!(moved, "lib/app.ex", "main side\n") end
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    run = parked(loop)
    assert run.ask =~ "moved and conflicts with branch"
    assert run.kind == "base_moved"
    assert ask_row(stream, run)["kind"] == "base_moved"

    stale = root!(dir, "stale")
    meta = File.read!(Path.join(stale, "openspec/changes/c/.openspec.yaml"))

    {{:ok, :waiting, loop}, _} =
      run_loop(stale, ["c"], [
        %{
          write: %{"lib/a.ex" => "a", @scr => "the contract is not approved here\n"},
          run: fn _ ->
            land!(stale, "openspec/changes/c/.openspec.yaml", meta <> "status: approved\n")
          end
        }
      ])

    run = parked(loop)
    assert run.ask == "change request filed: #{@scr}; answer with mix lagrange.loop answer"
    assert run.kind == "stale_approval"
    assert ask_row(stream, run)["kind"] == "stale_approval"
  end

  @tag scenario: "coding-loop/FR-792/S2"
  test "a coder's question is an agent park", %{dir: dir, stream: stream} do
    root = root!(dir, "agent")

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a", @scr => "status: approved is what I need\n"}}
      ])

    run = parked(loop)
    assert run.kind == "agent"
    assert ask_row(stream, run)["kind"] == "agent"
  end
end
