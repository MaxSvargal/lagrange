defmodule Mix.Tasks.Gatehouse.DoorTest do
  # protects: gates/FR-058, admission before the compile ships as an installed archive
  use ExUnit.Case, async: true

  import Gatehouse.SeatCase

  alias Gatehouse.Seat

  @version Mix.Project.config()[:version]

  defp product(opts, deps) do
    dir = Path.join(opts[:state], "product")
    File.mkdir_p!(Path.join(dir, "marker/lib"))
    {_, 0} = System.cmd("git", ["init", "-q", "-b", "main", dir])

    seat = opts |> Keyword.take([:state, :port, :shares, :retry_ms]) |> Map.new()
    config = Path.join([dir, ".git", "gatehouse", "config.json"])
    File.mkdir_p!(Path.dirname(config))
    File.write!(config, JSON.encode!(%{seat: Map.merge(seat, %{cpus: 8, memory_gb: 16})}))

    File.write!(Path.join(dir, ".gatehouse.exs"), ~s|raise "an invalid .gatehouse.exs"\n|)

    File.write!(Path.join(dir, "marker/mix.exs"), """
    defmodule Marker.MixProject do
      use Mix.Project
      def project, do: [app: :marker, version: "0.1.0"]
    end
    """)

    File.write!(Path.join(dir, "marker/lib/marker.ex"), """
    defmodule Marker do
      File.write!(System.fetch_env!("COMPILED"), "compiled")
    end
    """)

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Product.MixProject do
      use Mix.Project

      def project do
        [
          app: :product,
          version: "0.1.0",
          deps: [{:marker, path: "marker"} | #{inspect(deps)}],
          aliases: [
            precommit: [
              "gatehouse.door precommit",
              fn _ -> File.write!(System.fetch_env!("STEP"), "ran") end,
              "compile"
            ]
          ]
        ]
      end
    end
    """)

    dir
  end

  defp archives(opts, installed?) do
    dir = Path.join(opts[:state], "archives")
    name = "gatehouse_seat-#{@version}"
    File.mkdir_p!(dir)
    target = Path.join([dir, name, name, "ebin"])

    if installed? do
      File.mkdir_p!(target)
      File.cp_r!(ebin(), target)
    end

    dir
  end

  defp env(opts, archives) do
    [
      {"MIX_ARCHIVES", archives},
      {"COMPILED", Path.join(opts[:state], "compiled")},
      {"STEP", Path.join(opts[:state], "step")}
    ]
  end

  @tag scenario: "gates/FR-058/S1"
  test "gates/FR-058/S1 a full seat holds the run before any dependency compiles" do
    opts = seat(cpus: 8, memory_gb: 16)
    dir = product(opts, [])
    full = Seat.request("prepush", :heavy, Keyword.merge(opts, worktree: "/other", cpu: 8))
    {:ok, holder} = Seat.take(full, opts)

    run = mix_process(dir, ["precommit"], env(opts, archives(opts, true)))
    await_line(run, "waits", 60_000)
    refute File.exists?(Path.join(opts[:state], "compiled"))
    refute File.exists?(Path.join(opts[:state], "step"))

    Seat.release(holder)
    assert {0, _output} = await_output(run)
    assert File.read!(Path.join(opts[:state], "step")) == "ran"
    assert File.read!(Path.join(opts[:state], "compiled")) == "compiled"
  end

  @tag scenario: "gates/FR-058/S3"
  test "gates/FR-058/S3 a Mix home without the archive runs the gate unseated with one warning" do
    opts = seat()
    dir = product(opts, [{:gatehouse_seat, path: Path.expand("../../..", __DIR__)}])

    run = mix_process(dir, ["precommit"], env(opts, archives(opts, false)))
    {status, output} = await_output(run)

    assert status == 0, output
    assert [_warning] = Regex.scan(~r/mise install/, output)
    assert output =~ "unseated"
    assert File.read!(Path.join(opts[:state], "step")) == "ran"
    assert Seat.holders(opts) == []
  end
end
