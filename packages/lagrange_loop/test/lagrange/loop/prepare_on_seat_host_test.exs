# protects: coding-loop/FR-2128 a checkout on a host whose mix is lagrange-mix runs only deps.get, with the toolchain's
# mix, so no preparation waits for a seat and deps/ holds what mix.lock locks (coding-loop/FR-448); coding-loop/FR-2129 each preparation records the wall of each of its steps and the
# report prints each step's median
defmodule Lagrange.Loop.PrepareOnSeatHostTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Prepared, Worktree}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  defp prepared(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "prepared")
    |> Ash.read!()
  end

  # A mix runner whose clock moves 500 s on `compile` and 10 s on any other step.
  defp stubs(test) do
    {:ok, clock} = Agent.start_link(fn -> 0 end)

    cmd = fn [exe | args], _dir, env ->
      send(test, {:mix, args})
      send(test, {:exe, exe, env})
      Agent.update(clock, &(&1 + if(args == ["compile"], do: 500_000, else: 10_000)))
      {"", 0}
    end

    [cmd: cmd, clock: fn -> Agent.get(clock, & &1) end, cpu: fn -> 0 end]
  end

  # A `mix` that resolves, through a link, to a file named `name`.
  defp mix_named(_dir, name) do
    bin = Path.join(System.tmp_dir!(), "prepare-mix-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf(bin) end)
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, name), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, name), 0o755)
    File.ln_s!(name, Path.join(bin, "mix"))
    Path.join(bin, "mix")
  end

  defp ran do
    receive do
      {:mix, args} -> [args | ran()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-2128/S1"
  test "a host whose mix is lagrange-mix prepares a checkout with deps.get alone", %{dir: dir} do
    root = repo!(dir, %{})
    path = Path.join(dir, "wt")
    mix = mix_named(dir, "lagrange-mix")

    assert :ok =
             Worktree.create(
               root,
               path,
               "loop/c/1",
               "main",
               stubs(self()) ++ [mix: mix, warm: nil]
             )

    assert ran() == [["deps.get"]]
    {:ok, toolchain} = Lagrange.Loop.ServiceUnit.mix()
    assert_received {:exe, ^toolchain, _env}

    assert [%{data: %{"remote" => true, "steps_ms" => steps, "status" => "ok"}}] =
             prepared(root)

    assert steps == %{"deps.get" => 10_000}
  end

  # {seed whole?, offline exit, online exit, fetches as HEX_OFFLINE values, hit?, miss?}
  @fetches [
    {true, 0, 0, ["1"], true, false},
    {true, 1, 0, ["1", nil], false, true},
    {true, 1, 1, ["1", nil], false, true},
    {false, 0, 0, [nil], false, false},
    {false, 0, 1, [nil], false, false}
  ]

  @tag scenario: "coding-loop/FR-2128/S3"
  test "a shim host fetches a dependency its seed lacks, offline first, and never fails on it", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    mix = mix_named(dir, "lagrange-mix")
    {:ok, toolchain} = Lagrange.Loop.ServiceUnit.mix()

    for {whole, offline, online, fetches, hit, miss} = row <- @fetches do
      test = self()

      cmd = fn [exe | ["deps.get"]], _dir, env ->
        hex = Enum.find_value(env, fn {k, v} -> if k == "HEX_OFFLINE", do: v end)
        send(test, {:fetch, exe, hex})
        {"could not fetch ash_sdui_daisyui", if(hex, do: offline, else: online)}
      end

      assert :ok = Worktree.prepare(root, cmd: cmd, mix: mix, offline: whole, root: root)

      seen =
        Stream.repeatedly(fn ->
          receive do
            {:fetch, ^toolchain, hex} -> hex
          after
            0 -> :done
          end
        end)
        |> Enum.take_while(&(&1 != :done))

      assert seen == fetches, inspect(row)

      assert %{data: %{"hit" => ^hit, "miss" => ^miss, "status" => "ok"}} =
               root |> prepared() |> Enum.max_by(& &1.seq),
             inspect(row)
    end
  end

  @tag scenario: "coding-loop/FR-2128/S2"
  test "a host whose mix is the toolchain's prepares and checks the checkout as before", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    path = Path.join(dir, "wt")
    mix = mix_named(dir, "mix-1.20")

    assert :ok =
             Worktree.create(
               root,
               path,
               "loop/c/1",
               "main",
               stubs(self()) ++ [mix: mix, warm: nil]
             )

    assert ran() == [
             ["deps.get"],
             ["compile"],
             ["gatehouse.githooks"],
             ["deps.loadpaths", "--no-compile"]
           ]

    assert [%{data: %{"remote" => false}}] = prepared(root)
  end

  @tag scenario: "coding-loop/FR-2129/S1"
  test "a preparation records the wall of each step", %{dir: dir} do
    root = repo!(dir, %{})

    assert :ok =
             Worktree.prepare(
               root,
               stubs(self()) ++ [root: root, mix: mix_named(dir, "mix-1.20")]
             )

    assert [%{data: %{"wall_ms" => 520_000, "steps_ms" => steps}}] = prepared(root)

    assert steps == %{"deps.get" => 10_000, "compile" => 500_000, "gatehouse.githooks" => 10_000}
  end

  @tag scenario: "coding-loop/FR-2129/S2"
  test "the report prints each step's median beside the wall", %{dir: dir} do
    root = repo!(dir, %{})

    for n <- 1..4 do
      Prepared.record(root, nil, %{
        "wall_ms" => n * 100_000,
        "cpu_ms" => 1_000,
        "source" => "slot",
        "hit" => true,
        "steps_ms" => %{"deps.get" => n * 10_000, "compile" => n * 90_000}
      })
    end

    Prepared.record(root, nil, %{
      "wall_ms" => 0,
      "cpu_ms" => 0,
      "source" => "slot",
      "remote" => true
    })

    report = Prepared.report(Prepared.events(root, DateTime.add(DateTime.utc_now(), -60)))

    assert report["steps_median_ms"] == %{"compile" => 180_000, "deps.get" => 20_000}
    assert report["remote"] == 1

    out =
      capture_io(fn ->
        Mix.Tasks.Lagrange.Loop.command(["prepared", "--days", "1"], root: root)
      end)

    assert out =~ "steps: median compile 180.0 s, deps.get 20.0 s"
    assert out =~ "without a mix command: 1"
  end
end
