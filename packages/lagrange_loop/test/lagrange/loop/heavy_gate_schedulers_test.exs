defmodule Lagrange.Loop.HeavyGateSchedulersTest do
  # protects: coding-loop/FR-419/S3, a heavy gate check on a host that bounds
  # heavy runs starts with that bound as its seats and no `+S`, so the run and
  # its test lanes share the host's cores by the heavy runs, not by the turns
  # guards: Lagrange.Loop.VmSchedulers
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  @quiet "+sbwt none +sbwtdcpu none +sbwtdio none"

  @gate """
  #!/bin/sh
  printf 'GATEHOUSE_SEATS=%s\\nERL_AFLAGS=%s\\n' "$GATEHOUSE_SEATS" "$ERL_AFLAGS" > "$(dirname "$0")/$GATE_OUT"
  echo '{"name":"format","status":"passed","findings":[]}'
  """

  setup %{dir: dir} do
    gate = Path.join(dir, "gate.sh")
    File.write!(gate, @gate)
    File.chmod!(gate, 0o755)
    {:ok, root: repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}), gate: gate}
  end

  # The env `gate` starts with on a machine of 16 schedulers and 12 turns at once.
  defp printed(%{dir: dir, root: root, gate: script}, gate, loop_env) do
    out = "#{gate}-#{System.unique_integer([:positive])}.out"

    Gate.check(root, gate, "main",
      command: [script],
      env: [{"GATE_OUT", out}],
      seats: 12,
      cpus: 16,
      loop_env: loop_env
    )

    dir
    |> Path.join(out)
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Map.new(&List.to_tuple(String.split(&1, "=", parts: 2)))
  end

  @tag scenario: "coding-loop/FR-419/S3"
  test "a heavy gate under a host bound takes the bound's seats and no +S", ctx do
    host = %{"GATEHOUSE_HOST_HEAVY_RUNS" => "1"}

    assert %{"GATEHOUSE_SEATS" => "1", "ERL_AFLAGS" => @quiet} = printed(ctx, "prepush", host)

    assert %{"GATEHOUSE_SEATS" => "12", "ERL_AFLAGS" => "+S 2:2 " <> @quiet} =
             printed(ctx, "precommit", host)
  end

  @tag scenario: "coding-loop/FR-419/S3"
  test "a heavy gate with no host bound keeps the turns' share", ctx do
    assert %{"GATEHOUSE_SEATS" => "12", "ERL_AFLAGS" => "+S 2:2 " <> @quiet} =
             printed(ctx, "prepush", %{})
  end

  @tag scenario: "coding-loop/FR-419/S3"
  test "the loop's own values stay on a heavy gate", ctx do
    env = %{
      "GATEHOUSE_HOST_HEAVY_RUNS" => "2",
      "GATEHOUSE_SEATS" => "3",
      "ERL_AFLAGS" => "+S 6:6"
    }

    assert %{"GATEHOUSE_SEATS" => "3", "ERL_AFLAGS" => "+S 6:6 " <> @quiet} =
             printed(ctx, "prepush", env)
  end
end
