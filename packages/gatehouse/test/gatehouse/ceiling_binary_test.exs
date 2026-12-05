defmodule Gatehouse.CeilingBinaryTest do
  use ExUnit.Case, async: true
  # protects: verification/FR-1584, a ceiling halt names the processes holding refc binary

  defp vm(code) do
    pa = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd(System.find_executable("elixir"), pa ++ ["-e", code],
      env:
        Gatehouse.Tests.ChildEnv.env([{"GATEHOUSE_VM_CEILING", nil}, {"GATEHOUSE_HEAP_CAP", nil}]),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "verification/FR-1584/S1"
  test "a ceiling halt names the process that references the most binary" do
    {out, status} =
      vm("""
      ceiling = :erlang.memory(:total) + 200 * 1024 * 1024
      me = self()

      holder =
        spawn(fn ->
          Process.set_label(:holder)

          receive do
            {:keep, binaries} ->
              send(me, :held)
              receive do: (:stop -> length(binaries))
          end
        end)

      {sender, ref} =
        spawn_monitor(fn ->
          send(holder, {:keep, for(_ <- 1..300, do: :binary.copy(<<1>>, 1024 * 1024))})
        end)

      receive do: ({:DOWN, ^ref, :process, ^sender, _} -> :ok)
      receive do: (:held -> :ok)
      Gatehouse.Ceiling.start(ceiling: ceiling)
      IO.puts("missed")
      """)

    assert status == 137, out
    refute out =~ "missed"

    assert [_, held] = Regex.run(~r/held binary: #PID<[\d.]+> (\d+) MB :holder/, out), out
    assert String.to_integer(held) >= 300, out

    assert [_, share] = Regex.run(~r/held binary: .*top five reference (\d+)% of binary/, out),
           out

    assert String.to_integer(share) >= 90, out
  end
end
