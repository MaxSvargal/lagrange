defmodule Gatehouse.FirstRedTest do
  @moduledoc """
  `testing/FR-1238`: a failing step is published when it ends, and the diff's
  own tests run before the tests they reach.
  """
  # protects: a red that waits for the end of a 20-minute gate, and a changed
  # test that waits behind forty others.
  # Sync: it sets the gate root and the heavy-run port.
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, Events, Gates, GitFixture}
  alias Gatehouse.Tests.{Closure, Risk, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  defmodule Gate do
    @moduledoc false
    # `early` fails after `lag` ms. `late` runs after `early` is finished and its
    # red recorded, and looks at the event file from inside: the event is there
    # when the next step starts, with no wait on a clock (testing/FR-1294).
    def steps(gate), do: steps(gate, 0)

    def steps(_gate, lag) do
      [
        %Gatehouse.Step{
          name: "early",
          after: [],
          run: fn _ ->
            # The injected slowness: the red ends after `lag` ms.
            receive do
            after
              lag -> :ok
            end

            {:error, "lib/a.ex:1: first failure"}
          end,
          fix: {:edit, "x"}
        },
        %Gatehouse.Step{
          name: "late",
          after: ["early"],
          run: fn _ ->
            root = Gatehouse.Config.root()
            seen = Gatehouse.Events.read(root, kind: "step_red", with_test: true)
            File.write!(Path.join(root, "seen.bin"), :erlang.term_to_binary(seen))

            :ok
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  defmodule SlowGate do
    @moduledoc false
    # `early` ends 3 s in, well past the 1 s the old concurrent `late` waited.
    def steps(gate), do: Gate.steps(gate, 3_000)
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

    on_exit(fn ->
      for key <- [:root, :docker_free_bytes, :heavy_port, :disk_floor_env],
          do: Config.delete_override(key)
    end)

    {:ok, dir: dir}
  end

  @tag scenario: "testing/FR-1238/S1"
  test "a failing step is printed and recorded when it ends, before the later steps end", %{
    dir: dir
  } do
    # The gate raises at its end for the failed step; the red was out by then.
    # `all: true`: `early` fails fast needing nothing, a cheap red under
    # `testing/FR-1321` that would stop `late`; the whole run keeps going.
    assert_raise Mix.Error, fn ->
      Gates.main(:prepush, [gates: Gate], free: 40 * @gib, all: true)
    end

    assert [event] = dir |> Path.join("seen.bin") |> File.read!() |> :erlang.binary_to_term()
    assert event["data"]["step"] == "early"
    assert event["data"]["failures"] == 1
    assert is_binary(event["data"]["tree"])

    assert_received {:mix_shell, :error, ["lib/a.ex:1: first failure"]}
    assert_received {:mix_shell, :error, ["red: early failed after" <> _]}
    # The other step still ran: keep-going stays.
    assert [_ | _] = Events.read(dir, kind: "step_red", with_test: true)
  end

  @tag scenario: "testing/FR-1294/S2"
  @tag timeout: 120_000
  test "the red is read from inside the later step even when the early step ends late", %{
    dir: dir
  } do
    assert_raise Mix.Error, fn ->
      Gates.main(:prepush, [gates: SlowGate], free: 40 * @gib, all: true)
    end

    assert [event] = dir |> Path.join("seen.bin") |> File.read!() |> :erlang.binary_to_term()
    assert event["data"]["step"] == "early"
  end

  @settings """
  [tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], globals: ["mix.lock"], store: "proj-test-passes"]]
  """

  defp module(name), do: "defmodule Proj.#{name} do\n  def go, do: :ok\nend\n"

  defp test_of(name, uses),
    do:
      "defmodule Proj.#{name}Test do\n  use ExUnit.Case\n  test \"t\", do: Proj.#{uses}.go()\nend\n"

  @tag scenario: "testing/FR-1238/S2"
  test "the diff's own test file ranks before the tests that reach the changed module", %{
    dir: dir
  } do
    files =
      for n <- 1..40, into: %{"lib/m.ex" => module("M"), ".gatehouse.exs" => @settings} do
        {"test/reach_#{n}_test.exs", test_of("Reach#{n}", "M")}
      end
      |> Map.put("test/demo_root_test.exs", test_of("DemoRoot", "M"))

    GitFixture.repo!(dir, files)
    GitFixture.git!(dir, ~w(update-ref refs/remotes/origin/main HEAD))
    File.write!(Path.join(dir, "lib/m.ex"), "defmodule Proj.M do\n  def go, do: :changed\nend\n")

    File.write!(
      Path.join(dir, "test/demo_root_test.exs"),
      test_of("DemoRoot", "M") <> "# changed\n"
    )

    graph = Closure.build(dir, ports: %{})
    ranks = Risk.ranks(graph, Risk.changed(dir), Store.default(dir), graph.tests)

    assert ranks["test/demo_root_test.exs"] == 0
    assert ranks["test/reach_1_test.exs"] == 1

    assert Enum.min_by(ranks, fn {_test, rank} -> rank end) |> elem(0) ==
             "test/demo_root_test.exs"
  end
end
