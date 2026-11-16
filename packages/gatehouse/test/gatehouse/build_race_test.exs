defmodule Gatehouse.BuildRaceTest do
  # protects: a step that a build race fails once runs once more and passes,
  # with the race recorded as an environment end naming the path, and a fault
  # that stays fails the step with the second run's output, after one rerun
  # only (`testing/FR-1230`).
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Step}

  @path "/w/_build/dev/lib/app/consolidated/Elixir.Enumerable.beam"

  defp counter do
    counter = :counters.new(1, [])

    fn ->
      :counters.add(counter, 1, 1)
      :counters.get(counter, 1)
    end
  end

  defp step(run), do: %Step{name: "race", run: run, fix: {:edit, "x"}}

  defp race!(run),
    do: raise(File.Error, reason: :enoent, action: "write to file", path: "#{@path}.#{run}")

  defp race_lines do
    Stream.repeatedly(fn ->
      receive do
        {:mix_shell, :error, [line]} -> line
      after
        0 -> nil
      end
    end)
    |> Enum.take_while(& &1)
    |> Enum.filter(&(&1 =~ "environment: build race"))
  end

  @tag scenario: "testing/FR-1230/S1"
  test "a race then a pass: the step passes and records one environment end naming the path" do
    next = counter()

    [result] =
      Gates.run([
        step(fn _argv ->
          case next.() do
            1 -> race!(1)
            _ -> :ok
          end
        end)
      ])

    assert result.status == :ok
    assert result.stats["build_race"] == "#{@path}.1"
    assert [line] = race_lines()
    assert line =~ "race"
    assert line =~ "#{@path}.1"
  end

  @tag scenario: "testing/FR-1230/S2"
  test "a fault that stays: the step fails with the second run's output" do
    next = counter()

    # A third run would pass, so a rerun without a bound hides the fault.
    [result] =
      Gates.run([
        step(fn _argv ->
          case next.() do
            run when run <= 2 -> race!(run)
            _ -> :ok
          end
        end)
      ])

    assert result.status == :failed
    assert result.message =~ "#{@path}.2"
    refute result.message =~ "#{@path}.1"
    assert next.() == 3
    assert [_one] = race_lines()
  end

  @tag scenario: "testing/FR-1230/S1"
  test "a file error outside the consolidated protocols runs once" do
    next = counter()

    [result] =
      Gates.run([
        step(fn _argv ->
          next.()
          raise File.Error, reason: :enoent, action: "read file", path: "/w/lib/a.ex"
        end)
      ])

    assert result.status == :failed
    assert next.() == 2
    assert race_lines() == []
  end
end
