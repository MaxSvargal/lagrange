defmodule Lagrange.Loop.PreformatTest do
  @moduledoc """
  `coding-loop/FR-452`: after a coder turn and before its gate check the
  runner formats the files the turn changed that the formatter's inputs
  match, records one `preformat` event, and goes on to the gate whatever
  the formatter's exit; a turn with no matching file runs no formatter.

  The coder is scripted, `mix` is a recording wrapper around the real one,
  and the gate fails the first `lib/*.ex` file `mix format
  --check-formatted` refuses.
  """
  # protects: coding-loop/FR-452, a turn's unformatted file that costs a gate red, a formatter failure that stops the run, or a formatter run on a turn with no Elixir change
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  @unformatted "defmodule A do\ndef a,   do: 1\nend\n"

  setup %{dir: dir} do
    real = System.find_executable("mix") || flunk("no mix on the PATH")
    log = Path.join(dir, "mix.log")

    mix =
      script!(dir, "mix", """
      #!/bin/sh
      echo "$*" >> "#{log}"
      exec "#{real}" "$@"
      """)

    gate =
      script!(dir, "gate.sh", """
      #!/bin/sh
      for f in lib/*.ex; do
        if ! "#{real}" format --check-formatted "$f" >/dev/null 2>&1; then
          echo '{"name":"format","status":"failed","findings":[{"file":"'"$f"'","line":1,"message":"not formatted"}],"fix":"mix format"}'
          exit 1
        fi
      done
      echo '{"name":"format","status":"passed","findings":[]}'
      """)

    opts = [
      check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end,
      preformat: [mix: mix]
    ]

    {:ok, log: log, opts: opts}
  end

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  defp root!(dir) do
    repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
      files: %{".formatter.exs" => ~s([inputs: ["lib/**/*.ex"]]\n)}
    )
  end

  defp calls(log) do
    case File.read(log) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  @tag scenario: "coding-loop/FR-452/S1"
  test "coding-loop/FR-452/S1 an unformatted change is formatted before the gate, which passes",
       %{dir: dir, log: log, opts: opts} do
    root = root!(dir)
    turn = %{write: %{"lib/a.ex" => @unformatted, "docs/a.md" => "# A\n"}}

    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], [turn], opts)

    assert [%{data: data}] = events(loop, "preformat")
    assert data == %{"files" => ["lib/a.ex"], "rewritten" => ["lib/a.ex"], "exit" => 0}
    assert calls(log) == ["format lib/a.ex"]
    assert [%{data: %{"passed" => true}}] = events(loop, "check")
  end

  @tag scenario: "coding-loop/FR-452/S2"
  test "coding-loop/FR-452/S2 a file the formatter cannot parse reaches the gate", %{
    dir: dir,
    opts: opts
  } do
    root = root!(dir)
    broken = %{write: %{"lib/b.ex" => "defmodule B do\ndef b(  do: 1\nend\n"}}
    fixed = %{write: %{"lib/b.ex" => "defmodule B do\n  def b, do: 1\nend\n"}}

    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], [broken, fixed], opts)

    assert [first, second] = Enum.map(events(loop, "preformat"), & &1.data)
    assert %{"files" => ["lib/b.ex"], "rewritten" => []} = first
    assert first["exit"] != 0
    assert second == %{"files" => ["lib/b.ex"], "rewritten" => [], "exit" => 0}

    assert [red, green] = Enum.map(events(loop, "check"), & &1.data)
    assert %{"passed" => false, "findings" => [%{"file" => "lib/b.ex"}]} = red
    assert green["passed"]
  end

  @tag scenario: "coding-loop/FR-452/S3"
  test "coding-loop/FR-452/S3 a turn with no Elixir change runs no formatter", %{
    dir: dir,
    log: log,
    opts: opts
  } do
    root = root!(dir)

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"docs/a.md" => "# A\n"}}], opts)

    assert calls(log) == []
    assert events(loop, "preformat") == []
    assert [%{data: %{"passed" => true}}] = events(loop, "check")
  end
end
