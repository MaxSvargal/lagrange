defmodule Gatehouse.CappedHeapTest do
  @moduledoc """
  A step's peak is the largest heap one of its processes held after a garbage
  collection, so a slow run reads what a fast one reads (`verification/FR-905`).
  """
  use ExUnit.Case, async: true
  # guards: the registries step peaked 34 to 159 MB on one tree against a 17 MB row,
  # because a 200 ms sample of the node caught more garbage the slower the host ran

  alias Gatehouse.Capped

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @mb 1024 * 1024
  @cap 1024 * @mb

  # Holds about 32 MB of live list cells while it builds and drops 300 lists
  # of about 1 MB each; `pause` runs after every drop.
  defp step(pause) do
    fn ->
      live = Enum.to_list(1..2_000_000)

      sum =
        Enum.reduce(1..300, 0, fn i, acc ->
          junk = Enum.to_list(i..(i + 65_535))
          pause.()
          acc + :erlang.phash2(junk)
        end)

      {length(live), sum}
    end
  end

  @tag scenario: "verification/FR-905/S3"
  test "a run paused after every allocation reports the peak of a straight run" do
    assert Capped.measure() == :heap

    {:ok, value, straight} = Capped.run(step(fn -> :ok end), @cap, sample: true)

    {:ok, ^value, slowed} =
      Capped.run(step(fn -> receive(after: (5 -> :ok)) end), @cap, sample: true)

    assert straight >= 30 * @mb, "straight run peaked at #{Capped.mb(straight)} MB"
    assert slowed >= 30 * @mb, "slowed run peaked at #{Capped.mb(slowed)} MB"

    assert abs(straight - slowed) <= @mb,
           "#{Capped.mb(straight)} MB straight against #{Capped.mb(slowed)} MB slowed"
  end

  # Each run is a VM of its own: the system monitor is one per node, and this
  # test must not take it from the suite's node.
  defp precommit_row(dir, hold?) do
    hold =
      if hold?,
        do:
          ":erlang.system_monitor(spawn(fn -> Process.sleep(:infinity) end), [{:large_heap, 1_000_000_000}])",
        else: ":ok"

    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(dir)})
    #{hold}

    defmodule Steps do
      def steps(:precommit),
        do: [%Gatehouse.Step{name: "held_step", run: fn _ -> :ok end, fix: {:edit, "x"}}]
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], [])
    {holder, _} = :erlang.system_monitor()
    IO.puts("heaps holds the monitor: \#{holder == Process.whereis(Gatehouse.Capped.Heaps)}")
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    {out, 0} = System.cmd("elixir", paths ++ ["-e", script], cd: dir, stderr_to_stdout: true)
    [row] = Regex.run(~r/^\s+held_step\s.*$/m, out) || flunk(out)
    {row, out}
  end

  test "a step falls back to the sampler, and says so, while another process holds the monitor",
       %{tmp_dir: dir} do
    File.write!(Path.join(dir, "a.txt"), "a\n")
    File.write!(Path.join(dir, ".gatehouse.exs"), ~s([base: "main"]\n))

    for args <- [~w(init -q -b main), ~w(add -A), ~w(commit -q -m base)],
        do:
          {_, 0} =
            System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args], cd: dir)

    {row, out} = precommit_row(dir, true)
    assert row =~ "sampled", row
    assert out =~ "heaps holds the monitor: false", out

    {row, out} = precommit_row(dir, false)
    assert row =~ ~r/\b4 MB$/, row
    refute row =~ "sampled", row
    assert out =~ "heaps holds the monitor: true", out
  end
end
