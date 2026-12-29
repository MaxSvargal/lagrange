# protects: coding-loop/FR-10324 one raising watch tick step is a critical item naming it, every
# other step still runs and only a complete tick is stamped; coding-loop/FR-10325 one raising
# health check is a critical finding naming it, the other checks still run and the items it
# opened before stay open.
defmodule Lagrange.Loop.WatchTickStepsTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{HealthPass, Watch}
  alias Lagrange.Loop.Store.Item

  defp open(root, key) do
    Item
    |> Ash.Query.filter(repo_root == ^root and key == ^key and is_nil(closed_at))
    |> Ash.Query.load(:severity)
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-10324/S1"
  test "each step raising alone leaves the others running and the tick unstamped",
       %{dir: dir} do
    root = repo!(dir, %{})
    clean = tick(root)
    assert clean.complete
    assert clean.failed == []
    steps = clean.steps
    assert "start" in steps and "hold_expiry" in steps and "train" in steps

    for name <- steps, name != "tick" do
      decision = tick(root, fault: name)
      refute decision.complete, name
      assert decision.failed == ["tick-step:" <> name]
      assert decision.steps -- [name] == steps -- [name] or name == "start", name
      assert [%{severity: "critical"}] = open(root, "tick-step:" <> name)
    end

    assert tick(root).complete
    assert Enum.all?(steps, &(open(root, "tick-step:" <> &1) == []))
  end

  @tag scenario: "coding-loop/FR-10324/S2"
  test "a whole tick that raises is one item and the watch goes on", %{dir: dir} do
    root = repo!(dir, %{})
    decision = Watch.tick(root, fault: "tick", base: "main")
    refute decision.complete
    assert decision.start == []
    assert [%{severity: "critical"}] = open(root, "tick-step:tick")
  end

  @tag scenario: "coding-loop/FR-10325/S1"
  test "each health check raising alone is a critical finding; the rest still run", %{dir: dir} do
    names =
      ~w(sessions steward units trainq seat_disk bare_checkout loop_checkout idle ticks asks
         directions accounts launch_window disk waste tokens canary slo gate_env delivery
         green_behind green_proofs main_red main_repair landed_draft endings agent_share reviews
         heartbeat tunings)a

    opts = [
      log: Path.join(dir, "none.log"),
      units: nil,
      verdicts: nil,
      disk: [dir],
      df: fn _ -> {:ok, 1, 100} end
    ]

    clean = HealthPass.findings(opts)
    assert Enum.any?(clean, &(&1.key =~ "disk"))

    for name <- names do
      found = HealthPass.findings([fault: name] ++ opts)
      key = "health-check:#{name}"
      assert [%{cause: cause}] = Enum.filter(found, &(&1.key == key)), key
      assert cause =~ "injected fault"
      if name != :disk, do: assert(Enum.any?(found, &(&1.key =~ "disk")), key)
    end

    assert "alert:health-check:disk" =~ ~r/#{Item.critical()}/
  end

  @tag scenario: "coding-loop/FR-10325/S1"
  test "a pass whose check raises keeps the items that check opened", %{dir: dir} do
    root = repo!(dir, %{})
    repo = HealthPass.repository(root)

    pass =
      &HealthPass.run(root, [log: Path.join(dir, "none.log"), units: nil, verdicts: nil] ++ &1)

    full = [disk: [dir], df: fn _ -> {:ok, 1, 100} end]
    assert [disk] = Enum.filter(pass.(full).opened, &(&1 =~ ~r/disk:(?!margin:)/))
    assert [%{id: id}] = open(repo, disk)

    assert pass.([fault: :disk] ++ full).resolved == []
    assert [%{id: ^id}] = open(repo, disk)
    assert [_] = open(repo, "alert:health-check:disk")

    assert disk in pass.(fault: :steward).resolved, "another raised check holds no disk item"
    assert open(repo, "alert:health-check:disk") == []
    assert [_] = open(repo, "alert:health-check:steward")

    pass.(full)
    [%{id: id}] = open(repo, disk)

    Lagrange.Loop.Repo.query!(
      "UPDATE items SET data = data - 'check' WHERE id = $1",
      [Ecto.UUID.dump!(id)]
    )

    pass.(fault: :steward)
    assert [_] = open(repo, disk), "an item that names no check waits for a whole pass"
    assert disk in pass.([]).resolved
  end
end
