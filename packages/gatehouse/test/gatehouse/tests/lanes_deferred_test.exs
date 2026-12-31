# protects: testing/FR-2082
defmodule Gatehouse.Tests.LanesDeferredTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Gatehouse.Gates
  alias Gatehouse.GitFixture
  alias Gatehouse.Result
  alias Gatehouse.Step
  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  defmodule Table do
    @moduledoc false
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes do
      env = Process.get(:lane_env, [])

      [
        {"test", "", ["--exclude", "browser"], [{"LANE", "test"} | env]},
        {"browser", "", ["--only", "browser"], [{"LANE", "browser"} | env]}
      ]
    end

    @impl true
    def split(_name), do: :single

    @impl true
    def deferred("browser"), do: [touch: ["assets/**", "lib/**/live/**"]]
    def deferred(_name), do: nil
  end

  defmodule Malformed do
    @moduledoc false
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"browser", "", [], []}]

    @impl true
    def split(_name), do: :single

    @impl true
    def deferred("browser"), do: [touch: []]
  end

  @order "test/shop/order_test.exs"
  @page "test/shop/page_test.exs"
  @line "lane browser deferred: no file of its touch set changed, the nightly runs it"

  @mix """
  #!/bin/sh
  [ "$1" = test ] && echo "$LANE" >> "$STARTED"
  echo "1 test, 0 failures"
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "shop")

    GitFixture.repo!(root |> tap(&File.mkdir_p!/1), %{
      ".gitignore" => ".store/\n",
      ".gatehouse.exs" =>
        ~s([tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], closure: :module, store: "shop-test-passes"]]\n),
      "lib/shop/order.ex" => "defmodule Shop.Order do\n  def go, do: :ok\nend\n",
      "lib/shop/page.ex" => "defmodule Shop.Page do\n  def go, do: :ok\nend\n",
      "assets/js/app.js" => "let shop = 1\n",
      @order =>
        "defmodule Shop.OrderTest do\n  use ExUnit.Case\n  test \"o\", do: Shop.Order.go()\nend\n",
      @page =>
        "defmodule Shop.PageTest do\n  use ExUnit.Case\n  @tag :browser\n  test \"p\", do: Shop.Page.go()\nend\n"
    })

    bin = Path.join(tmp, "bin")
    GitFixture.put!(bin, "mix", @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)

    Process.put(:lane_env, [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"STARTED", Path.join(tmp, "started")}
    ])

    Config.put_scoped(:base_env, :unset)
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    pool = Lanes.slot_pool(units: 2, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)
    %{root: root, started: Path.join(tmp, "started"), pool: pool}
  end

  defp branch!(root, file, body) do
    GitFixture.git!(root, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(root, file, body)
    GitFixture.commit!(root, "branch")
  end

  defp order!(root),
    do: branch!(root, "lib/shop/order.ex", "defmodule Shop.Order do\n  def go, do: :new\nend\n")

  # The lanes the run started, the lines it printed and its row of the gate's summary.
  defp affected(%{root: root, started: started, pool: pool}, args \\ []) do
    :ok = Lanes.affected(args, root: root, table: Table, slots: pool, compile: false)

    row =
      Gates.summary([
        %Result{
          step: %Step{name: "test.affected", run: nil, fix: nil},
          status: :ok,
          stats: Process.delete(:gatehouse_step_stats)
        }
      ])

    {started |> File.read!() |> String.split() |> Enum.uniq() |> Enum.sort(), lines(), row}
  end

  defp lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-2082/S1"
  test "an untouched slow lane is not started", ctx do
    order!(ctx.root)
    {started, lines, row} = affected(ctx)

    assert started == ["test"]
    assert @line in lines
    assert row =~ "deferred to the nightly: browser"
  end

  @tag scenario: "testing/FR-2082/S1"
  test "a file of the deferred lane that another lane runs too leaves no pass", ctx do
    order!(ctx.root)
    selection = Gatehouse.Tests.Affected.full(ctx.root)

    assert {[{"test", _, _, _}], %{tests: tests, run: run}, ["browser"]} =
             Lanes.deferring(Table, ctx.root, selection)

    assert Enum.sort(tests) == [@order, @page]
    %{keys: keys} = run |> File.read!() |> :erlang.binary_to_term()
    assert Map.keys(keys) == [Path.join(ctx.root, @order)]
  end

  @tag scenario: "testing/FR-2082/S1"
  test "GATEHOUSE_DEFERRED=run and a run of named files start the lane", ctx do
    order!(ctx.root)

    Config.with_scoped(:env, %{"GATEHOUSE_DEFERRED" => "run"}, fn ->
      assert {["browser", "test"], lines, _row} = affected(ctx)
      refute @line in lines
    end)

    File.rm!(ctx.started)
    assert {["browser", "test"], _lines, _row} = affected(ctx, ["--files", @page])
  end

  @tag scenario: "testing/FR-2082/S2"
  test "a touched slow lane runs", ctx do
    branch!(ctx.root, "assets/js/app.js", "let shop = 2\n")
    assert {["browser", "test"], lines, row} = affected(ctx)
    refute @line in lines
    refute row =~ "deferred"
  end

  @tag scenario: "testing/FR-2082/S2"
  test "a slow lane whose test reaches the change runs", ctx do
    branch!(ctx.root, "lib/shop/page.ex", "defmodule Shop.Page do\n  def go, do: :new\nend\n")
    assert {["browser", "test"], _lines, _row} = affected(ctx)
  end

  @tag scenario: "testing/FR-2082/S3"
  test "a run without a base runs every lane", ctx do
    assert {["browser", "test"], lines, row} = affected(ctx)
    refute @line in lines
    refute row =~ "deferred"
  end

  @tag scenario: "testing/FR-2082/S4"
  test "a malformed deferral is refused", ctx do
    config = Path.join(ctx.root, ".gatehouse.exs")
    text = File.read!(config)

    File.write!(
      config,
      String.replace(text, "[tests: [", "[tests: [lanes: #{inspect(Malformed)}, ")
    )

    error = assert_raise Mix.Error, fn -> Lanes.table(ctx.root) end
    assert error.message =~ "lane browser: `deferred:`"
  end
end
