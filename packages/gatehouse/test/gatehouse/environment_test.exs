defmodule Gatehouse.EnvironmentTest do
  @moduledoc "`testing/FR-1059` S1 to S5: a step the machine failed ends `environment`, not `failed`."
  use ExUnit.Case, async: true

  alias Gatehouse.{Catches, Config, Gates, GitFixture, Memory, Result, Step, Verdicts}
  alias Mix.Tasks.Gatehouse.Run

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mib 1024 * 1024
  @gib 1024 * @mib
  @enospc "** (File.Error) could not write to file \"x\": no space left on device"

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: Config.override(:environment_test_steps)
  end

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.heavy_port()

    Config.put_scoped(:heavy_port, port)
    Config.put_scoped(:heavy_runs, 1)
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    File.write!(Path.join(dir, ".gatehouse.exs"), "[gates: Gatehouse.EnvironmentTest.Gate]")

    on_exit(fn ->
      File.chmod(Path.join(dir, "_build"), 0o755)
    end)

    {:ok, dir: dir}
  end

  defp steps(list) do
    Config.put_scoped(
      :environment_test_steps,
      for {name, message} <- list do
        %Step{
          name: name,
          fix: {:edit, "x"},
          run: fn _ ->
            if ran = Config.override(:environment_test_ran), do: :counters.add(ran, 1, 1)
            if message, do: {:error, message}, else: :ok
          end
        }
      end
    )
  end

  # A reading that has room for the run's start and none once a step has run.
  # It counts steps, not readings: the start reads free space more than once
  # (the floor and the prepush preflight, `testing/FR-1236`).
  defp fills(after_bytes) do
    ran = :counters.new(1, [])
    Config.put_scoped(:environment_test_ran, ran)

    fn -> if :counters.get(ran, 1) == 0, do: 40 * @gib, else: after_bytes end
  end

  defp fake_docker(dir, status) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "docker"), "#!/bin/sh\nexit #{status}\n")
    File.chmod!(Path.join(bin, "docker"), 0o755)
    Config.put_scoped(:docker, Path.join(bin, "docker"))
  end

  defp shell_output(acc \\ []) do
    receive do
      {:mix_shell, _kind, [text]} -> shell_output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  defp ledger(dir) do
    case File.read(Catches.path(dir)) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  @tag scenario: "testing/FR-1059/S1"
  test "a full disk confirmed by the reading ends ENVIRONMENT and exits 75", %{dir: dir} do
    steps([{"build", @enospc}])

    assert catch_exit(Gates.main(:precommit, [gates: Gate], free: fills(90 * @mib))) ==
             {:shutdown, 75}

    output = shell_output()
    assert output =~ ~r/build\s+ENVIRONMENT.*disk: .*mix gatehouse\.lanes\.prune/
    assert Enum.filter(ledger(dir), &(&1 =~ "\tbuild\t")) == []
    refute File.exists?(Path.join(dir, "_build/precommit.passed"))
  end

  @tag scenario: "testing/FR-1059/S2"
  test "a read-only file system confirmed by the write probe ends ENVIRONMENT", %{dir: dir} do
    File.mkdir_p!(Path.join(dir, "_build"))
    File.chmod!(Path.join(dir, "_build"), 0o555)
    steps([{"build", "mkdir: /x: Read-only file system"}])

    unless writable?(dir) do
      assert catch_exit(Gates.main(:precommit, [gates: Gate], free: 40 * @gib)) ==
               {:shutdown, 75}

      assert shell_output() =~ ~r/build\s+ENVIRONMENT.*read-only/
    end
  end

  defp writable?(dir), do: File.write(Path.join([dir, "_build", "probe"]), "x") == :ok

  @tag scenario: "testing/FR-1059/S3"
  test "Docker down confirmed by a failing docker info ends ENVIRONMENT", %{dir: dir} do
    fake_docker(dir, 1)
    steps([{"containers", "Cannot connect to the Docker daemon at unix:///var/run/docker.sock"}])

    assert catch_exit(Gates.main(:precommit, [gates: Gate], free: 40 * @gib)) == {:shutdown, 75}
    assert shell_output() =~ ~r/containers\s+ENVIRONMENT.*docker: start Docker/
  end

  @tag scenario: "testing/FR-1059/S4"
  test "a test that only mentions the signature stays FAILED and is a catch", %{dir: dir} do
    steps([{"suite", "Assertion failed: " <> @enospc}])

    error =
      assert_raise Mix.Error, fn -> Gates.main(:precommit, [gates: Gate], free: 40 * @gib) end

    assert error.message =~ "1 failed"
    assert shell_output() =~ ~r/suite\s+FAILED/
    assert Enum.any?(ledger(dir), &(&1 =~ "\tsuite\tfailed\t"))
  end

  @tag scenario: "testing/FR-1059/S4"
  test "a plain failure on a tight disk stays FAILED: the probe alone does not decide" do
    steps([{"suite", "3 tests, 1 failure"}])

    assert_raise Mix.Error, fn ->
      Gates.main(:precommit, [gates: Gate], free: fills(90 * @mib))
    end

    assert shell_output() =~ ~r/suite\s+FAILED/
  end

  @missing_deps """
  gettext report:
  packages/billing: a fresh extract differs
  Unchecked dependencies for environment test:
    * telemetry (Hex package)
      the dependency is not available, run "mix deps.get"
  """

  @tag scenario: "testing/FR-1059/S1"
  @tag subject: "testing/FR-1059/S1/missing-deps-end-environment"
  test "a step Mix failed on a dependency the checkout lacks ends ENVIRONMENT, kind deps", %{
    dir: dir
  } do
    steps([{"gettext", @missing_deps}])

    assert catch_exit(Run.run(["precommit", "--json"])) == {:shutdown, 75}

    rows =
      for line <- String.split(shell_output(), "\n"),
          {:ok, %{"name" => _} = row} <- [JSON.decode(line)],
          do: row

    assert %{"status" => "environment", "kind" => "deps"} =
             Enum.find(rows, &(&1["name"] == "gettext"))

    assert Enum.filter(ledger(dir), &(&1 =~ "\tgettext\t")) == []
  end

  @tag scenario: "testing/FR-1059/S4"
  @tag subject: "testing/FR-1059/S4/deps-phrase-in-a-finding-stays-failed"
  test "a finding that only quotes the missing-dependency phrase stays FAILED" do
    steps([{"suite", "lib/a.ex:3: expected \"the dependency is not available\" in the reply"}])

    assert_raise Mix.Error, fn -> Gates.main(:precommit, [gates: Gate], free: 40 * @gib) end
    assert shell_output() =~ ~r/suite\s+FAILED/
  end

  @tag scenario: "testing/FR-1059/S5"
  test "code and environment together: both are named, the exit is 75 and no verdict is kept", %{
    dir: dir
  } do
    Config.put_scoped(:disk_free_bytes, fills(90 * @mib))
    steps([{"format", "lib/a.ex:1: not formatted"}, {"build", @enospc}])

    assert catch_exit(Run.run(["precommit", "--json"])) == {:shutdown, 75}

    rows =
      for line <- String.split(shell_output(), "\n"),
          {:ok, %{"name" => _} = row} <- [JSON.decode(line)],
          do: row

    assert %{"status" => "failed", "findings" => [%{"file" => "lib/a.ex"}]} =
             Enum.find(rows, &(&1["name"] == "format"))

    assert %{"status" => "environment", "kind" => "disk"} =
             Enum.find(rows, &(&1["name"] == "build"))

    assert Verdicts.path(dir) |> File.exists?() |> Kernel.not()
  end

  @tag scenario: "testing/FR-1059/S1"
  test "an environment step leaves no pass, catch or memory row, a failed step of the same gate does",
       %{dir: dir} do
    steps([{"fine", nil}, {"build", @enospc}])

    assert catch_exit(Gates.main(:prepush, [gates: Gate], free: fills(90 * @mib))) ==
             {:shutdown, 75}

    passed = File.read!(Path.join(dir, "_build/prepush.passed"))
    refute passed =~ "build\t"
    assert Enum.filter(ledger(dir), &(&1 =~ "\tbuild\t")) == []
    assert Enum.any?(ledger(dir), &(&1 =~ "\tfine\tok\t"))

    File.rm!(Catches.path(dir))
    assert_raise Mix.Error, fn -> Gates.main(:prepush, [gates: Gate], free: 40 * @gib) end

    assert Enum.any?(ledger(dir), &(&1 =~ "\tbuild\tfailed\t"))

    peaked = fn status ->
      [%Result{step: %Step{name: "build", run: nil, fix: nil}, status: status, peak: 50 * @mib}]
    end

    Memory.record(dir, peaked.(:environment))
    refute Map.has_key?(Memory.last(dir), "build")
    Memory.record(dir, peaked.(:failed))
    assert Map.has_key?(Memory.last(dir), "build")
  end

  test "a prepush whose wait for its seat runs out prints one heavy_run environment row and exits 75" do
    {:ok, holder} = :gen_tcp.listen(Config.override(:heavy_port), ip: {127, 0, 0, 1})
    Config.put_scoped(:heavy_wait_ms, 0)
    steps([{"fine", nil}])

    try do
      assert catch_exit(Run.run(["prepush", "--json"])) == {:shutdown, 75}
    after
      :gen_tcp.close(holder)
    end

    rows =
      for line <- String.split(shell_output(), "\n"),
          {:ok, %{"name" => _} = row} <- [JSON.decode(line)],
          do: row

    assert [%{"name" => "heavy_run", "status" => "environment", "kind" => "heavy_run"}] = rows
  end
end
