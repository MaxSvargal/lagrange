defmodule Lagrange.Hosting.ScriptQueueTest do
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Script

  @tag scenario: "sandbox/FR-312/S1"
  test "sandbox/FR-312/S1: two mix commands for one sandbox run one at a time" do
    record = %{id: "sandbox-#{System.unique_integer([:positive])}"}
    test = self()

    first =
      Task.async(fn ->
        Script.in_turn(
          record,
          "mix do deps.loadpaths --no-deps-check + compile < /dev/null",
          fn ->
            send(test, :first_holding)

            receive do
              :release -> :first_done
            end
          end
        )
      end)

    assert_receive :first_holding, 1_000

    second =
      Task.async(fn ->
        Script.in_turn(record, "cd /workspace && mix ash.codegen initial", fn ->
          send(test, :second_started)
          :second_done
        end)
      end)

    refute_receive :second_started, 200

    send(first.pid, :release)
    assert Task.await(first) == :first_done
    assert_receive :second_started, 1_000
    assert Task.await(second) == :second_done
  end

  @tag scenario: "sandbox/FR-312/S2"
  test "sandbox/FR-312/S2: other sandboxes and commands that are not mix do not wait" do
    record = %{id: "sandbox-#{System.unique_integer([:positive])}"}
    other = %{id: "sandbox-#{System.unique_integer([:positive])}"}
    test = self()

    holder =
      Task.async(fn ->
        Script.in_turn(record, "mix compile", fn ->
          :nested = Script.in_turn(record, "mix test", fn -> :nested end)
          send(test, :holding)

          receive do
            :release -> :ok
          end
        end)
      end)

    assert_receive :holding, 1_000
    assert Script.in_turn(record, "git status --porcelain", fn -> :ran end) == :ran
    assert Script.in_turn(other, "mix compile", fn -> :ran end) == :ran

    send(holder.pid, :release)
    assert Task.await(holder) == :ok
  end

  @tag scenario: "sandbox/FR-312/S3"
  test "sandbox/FR-312/S3: a test-env and a dev mix command for one sandbox run side by side" do
    record = %{id: "sandbox-#{System.unique_integer([:positive])}"}
    test = self()

    suite =
      Task.async(fn ->
        Script.in_turn(
          record,
          "cd /workspace && MIX_ENV=test timeout -s KILL 300 elixir -S mix test",
          fn ->
            send(test, :suite_holding)

            receive do
              :release -> :suite_done
            end
          end
        )
      end)

    assert_receive :suite_holding, 1_000

    assert Script.in_turn(record, "mix run --no-start -e 'Probe.main()'", fn -> :probe_ran end) ==
             :probe_ran

    send(suite.pid, :release)
    assert Task.await(suite) == :suite_done
  end
end
