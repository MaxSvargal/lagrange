defmodule Gatehouse.EventsHygieneTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  # protects: verification/FR-1128, an event holds no free text: a finding
  # is a step and a signature, and every writer's line keeps no input text

  import Gatehouse.GitFixture

  alias Gatehouse.{Catches, Events, Gates, Result, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @trace """
  ** (MatchError) no match of right hand side value at /Users/someone/lagrange/lib/a.ex:12
      (lagrange 0.1.0) /Users/someone/lagrange/lib/a.ex:12: A.run/1
      (elixir 1.18.0) lib/enum.ex:987: Enum.map/2
  """

  setup %{tmp_dir: dir} do
    repo!(dir, %{"a.txt" => "a"})
    %{root: dir}
  end

  @tag subject: "verification/FR-1128/S1"
  test "a finding becomes a signature", %{root: root} do
    Catches.record(root, "precommit", Gates.run([fail("compile", @trace)]), env: %{})

    [line] = lines(root, "gate_step")
    %{"data" => data} = JSON.decode!(line)

    assert %{"step" => "compile", "signature" => signature} = data
    assert byte_size(signature) == 12
    refute line =~ "/Users/"

    for trace_line <- String.split(@trace, "\n", trim: true),
        do: refute(line =~ String.trim(trace_line))

    moved =
      @trace
      |> String.replace("a.ex:12", "a.ex:13")
      |> String.replace("Enum.map/2", "Task.Supervised.invoke_mfa/2")

    assert Events.signature(moved) == signature
    refute Events.signature("** (ArgumentError) another failure") == signature
  end

  @tag subject: "verification/FR-1128/S2"
  property "no input text survives", %{root: root} do
    check all(text <- prose(), max_runs: 25) do
      path = Events.path(root)
      File.rm(path)

      results =
        Gates.run([fail("compile", text), pass("format")]) ++
          [
            %Result{step: pass("credo"), status: :warned, message: text},
            %Result{step: pass("sobelow"), status: :skipped, message: text}
          ]

      Catches.record(root, "precommit", results, env: %{})
      assert {:error, _} = Events.append(root, "refusal", %{"finding" => text}, env: %{})

      written = File.read!(path)
      assert written != ""

      for piece <- pieces(text, 12), do: refute(String.contains?(written, piece))
    end
  end

  @tag subject: "verification/FR-1128/S3"
  test "test and excluded events are skipped", %{root: root} do
    :ok = Events.append(root, "gate_step", %{"step" => "a"}, env: %{}, test: true)
    :ok = Events.append(root, "gate_step", %{"step" => "b"}, env: %{}, test: false)
    :ok = Events.append(root, "gate_step", %{"step" => "c"}, env: %{}, test: false)

    [_test, smoke, _live] = root |> lines("gate_step") |> Enum.map(&JSON.decode!(&1)["id"])
    :ok = Events.exclude(root, [smoke], "smoke", env: %{}, test: false)

    assert Events.count(root) == 1
    assert Events.count(root, with_test: true, with_excluded: true) == 3

    assert root |> Events.path() |> File.read!() |> String.split("\n", trim: true) |> length() ==
             4
  end

  @tag subject: "verification/FR-1128/S4"
  test "old events fold into weekly rows", %{root: root} do
    now = ~U[2026-11-06 12:00:00Z]
    monday = DateTime.add(now, -200, :day)

    for {day, status} <- [{0, "failed"}, {1, "ok"}, {2, "failed"}, {3, "ok"}, {4, "ok"}] do
      at = DateTime.add(monday, day, :day)
      data = %{"step" => "format", "status" => status, "seconds" => 1.5}
      :ok = Events.append(root, "gate_step", data, at: at, env: %{}, test: false)
    end

    recent = %{"step" => "format", "status" => "ok", "seconds" => 2}

    :ok =
      Events.append(root, "gate_step", recent,
        at: DateTime.add(now, -10, :day),
        env: %{},
        test: false
      )

    [recent_line] =
      root |> Events.path() |> File.read!() |> String.split("\n", trim: true) |> Enum.take(-1)

    for _run <- 1..2 do
      :ok = Events.compact(root, now: now)
      kept = root |> Events.path() |> File.read!() |> String.split("\n", trim: true)

      assert [aggregate, ^recent_line] = kept
      aggregate = JSON.decode!(aggregate)

      assert %{"kind" => "aggregate", "lane" => "main"} = aggregate
      assert %{"kind" => "gate_step", "week" => "2026-W17", "count" => 5} = aggregate["data"]
      assert aggregate["data"]["values"]["status"] == %{"failed" => 2, "ok" => 3}
      assert aggregate["data"]["sums"]["seconds"] == 7.5
    end
  end

  @tag subject: "verification/FR-1128/test-mark"
  test "a gate under the test environment writes live events", %{root: root} do
    paths = for path <- :code.get_path(), String.contains?(to_string(path), "_build"), do: path
    pa = Enum.flat_map(paths, &["-pa", to_string(&1)])

    script = """
    Mix.start()
    Mix.env(:test)
    :ok = Gatehouse.Events.append(System.argv() |> hd(), "gate_run", %{}, env: %{})
    """

    assert {_, 0} = System.cmd("elixir", pa ++ ["-e", script, root], stderr_to_stdout: true)
    assert [line] = lines(root, "gate_run")
    refute Map.has_key?(JSON.decode!(line), "test")

    :ok = Events.append(root, "gate_run", %{}, env: %{})
    assert [_, ours] = lines(root, "gate_run")
    assert JSON.decode!(ours)["test"] == true
  end

  defp prose do
    word = string(:alphanumeric, min_length: 3, max_length: 16)
    map(list_of(word, min_length: 4, max_length: 8), &Enum.join(&1, " "))
  end

  defp pieces(text, size) do
    for start <- 0..(byte_size(text) - size), do: binary_part(text, start, size)
  end

  defp lines(root, kind) do
    root
    |> Events.path()
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.filter(&(JSON.decode!(&1)["kind"] == kind))
  end

  defp pass(name), do: %Step{name: name, run: fn _ -> :ok end, fix: {:edit, "x"}}

  defp fail(name, message),
    do: %Step{name: name, run: fn _ -> Mix.raise(message) end, fix: {:edit, "x"}}
end
