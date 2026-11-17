defmodule Gatehouse.GatesCheapStageTest do
  @moduledoc """
  `testing/FR-1309`: the cheap stage of a prepush is the steps its recorded
  `gate_step` events measure as cheap, named in one line before the first
  step starts.
  """
  # protects: testing/FR-1309, a cheap stage declared by hand or read as a mean, which one slow pass or a new step would bend
  # Sync: it sets the gate root, the heavy-run port and GATEHOUSE_CHEAP_STEP_SECONDS.
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, Gates, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  defmodule Gate do
    @moduledoc false
    @names ~w(loop.rehearsal text openspec.check boundary.packages new_step)

    def steps(_gate) do
      for name <- @names,
          do: %Gatehouse.Step{name: name, after: [], run: fn _ -> :ok end, fix: nil}
    end
  end

  setup %{tmp_dir: dir} do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)

    Config.put_override(:heavy_port, port)
    Config.put_override(:disk_floor_env, :unset)
    Config.put_override(:root, dir)
    Config.put_override(:docker_free_bytes, {:ok, 100 * @gib})
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    System.delete_env("GATEHOUSE_CHEAP_STEP_SECONDS")

    on_exit(fn ->
      System.delete_env("GATEHOUSE_CHEAP_STEP_SECONDS")

      for key <- [:root, :docker_free_bytes, :heavy_port, :disk_floor_env],
          do: Config.delete_override(key)
    end)

    write_events(dir, history())
    {:ok, dir: dir}
  end

  # loop.rehearsal: 20 passes, median 12 s, and a red that does not count.
  # text: 9 passes of 12 s and one of 900 s, median 12 s and mean 100.8 s.
  # openspec.check: median 57 s. boundary.packages: median 1,274 s.
  # new_step: 4 passes of 3 s. Another gate's fast step does not count.
  defp history do
    rows =
      for(n <- 1..20, do: {"prepush", "loop.rehearsal", "ok", 11.0 + rem(n, 3)}) ++
        [{"prepush", "loop.rehearsal", "failed", 300.0}] ++
        for(_ <- 1..9, do: {"prepush", "text", "ok", 12.0}) ++
        [{"prepush", "text", "ok", 900.0}] ++
        for(n <- 1..7, do: {"prepush", "openspec.check", "ok", 53.0 + n}) ++
        for(n <- 1..20, do: {"prepush", "boundary.packages", "ok", 1264.0 + n}) ++
        for(_ <- 1..4, do: {"prepush", "new_step", "ok", 3.0}) ++
        for(_ <- 1..9, do: {"precommit", "boundary.packages", "ok", 2.0})

    Enum.shuffle(rows)
  end

  defp write_events(dir, rows) do
    path = Path.join(dir, ".git/gatehouse/events.jsonl")
    File.mkdir_p!(Path.dirname(path))

    lines =
      for {{gate, step, status, seconds}, n} <- Enum.with_index(rows) do
        event = %{
          "v" => 1,
          "id" => "fixture#{n}",
          "kind" => "gate_step",
          "data" => %{"gate" => gate, "step" => step, "status" => status, "seconds" => seconds}
        }

        [JSON.encode!(event), "\n"]
      end

    File.write!(path, lines)
  end

  # The run's shell lines in order; the stage line and the first `==>` line.
  defp run_prepush do
    Gates.main(:prepush, [gates: Gate], free: 40 * @gib)
    lines = drain([])
    stage = Enum.find_index(lines, &String.starts_with?(&1, "cheap stage:"))
    first = Enum.find_index(lines, &String.contains?(&1, "==> "))
    assert stage, "no stage line in #{inspect(lines)}"
    assert first == nil or stage < first
    Enum.at(lines, stage)
  end

  defp drain(lines) do
    receive do
      {:mix_shell, :info, [line]} -> drain([IO.iodata_to_binary(line) | lines])
    after
      0 -> Enum.reverse(lines)
    end
  end

  defp named(line), do: line |> String.replace_prefix("cheap stage: ", "") |> String.split(", ")

  @tag scenario: "testing/FR-1309/S1"
  test "a short step is in the stage, a long one is not, and one slow pass moves no median" do
    stage = named(run_prepush())
    assert "loop.rehearsal" in stage
    assert "text" in stage
    refute "boundary.packages" in stage
  end

  @tag scenario: "testing/FR-1309/S2"
  test "a step with fewer than 5 recorded passes is outside the stage" do
    assert "openspec.check" in named(run_prepush())
    refute "new_step" in named(run_prepush())
  end

  @tag scenario: "testing/FR-1309/S3"
  test "the threshold is GATEHOUSE_CHEAP_STEP_SECONDS" do
    assert "openspec.check" in named(run_prepush())
    System.put_env("GATEHOUSE_CHEAP_STEP_SECONDS", "30")
    stage = named(run_prepush())
    refute "openspec.check" in stage
    assert "loop.rehearsal" in stage
  end
end
