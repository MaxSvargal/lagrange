# protects: coding-loop/FR-2047 one read of an operator's products across the loop hosts
defmodule Lagrange.Loop.FleetTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Fleet
  alias Lagrange.Loop.Store.Event

  @refused "ssh: connect to host 10.0.0.2 port 22: Connection refused"

  defp fleet_file(dir) do
    path = Path.join(dir, "fleet.exs")

    File.write!(
      path,
      inspect(
        %{
          hosts: [
            %{name: "loop1", ssh: "loop@10.0.0.1", role: :loop, products: ["alpha", "beta"]},
            %{name: "loop2", ssh: "loop@10.0.0.2", role: :loop, products: ["gamma", "delta"]},
            %{name: "check", ssh: "gate@10.0.0.3", role: :check, products: ["alpha"]}
          ]
        },
        limit: :infinity
      )
    )

    path
  end

  defp product(dir, name) do
    root = repo!(Path.join(dir, name), %{"#{name}-change" => planned()})

    if name == "alpha" do
      Ash.create!(
        Event,
        %{repo_root: root, kind: "drift", data: %{"share" => "1/2", "changes" => 6}},
        action: :record
      )
    end

    root
  end

  @tag scenario: "coding-loop/FR-2047/S1"
  test "coding-loop/FR-2047/S1 one host is down", %{dir: dir} do
    file = fleet_file(dir)
    roots = Map.new(~w(alpha beta), &{&1, product(dir, &1)})
    root = repo!(dir, %{}, config: "[fleet: [file: #{inspect(file)}]]")
    test = self()

    runner = fn
      %{"name" => "loop1"}, product, path ->
        send(test, {:asked, product, path})

        row =
          Fleet.here(roots[product],
            digest: [
              claims: fn _ -> %{} end,
              checkin: [state_dir: Path.join(dir, "state"), load: fn -> 4.0 end, cpus: 10]
            ]
          )

        {:ok, JSON.encode!(row)}

      %{"name" => "loop2"}, _product, _path ->
        {:error, @refused}
    end

    LagrangeTestKit.Shell.capture()
    Mix.Tasks.Lagrange.Loop.command(~w(fleet --json), root: root, fleet_runner: runner)

    assert_received {:mix_shell, :info, [json]}
    rows = JSON.decode!(json)

    assert Enum.map(rows, &{&1["host"], &1["product"]}) == [
             {"loop1", "alpha"},
             {"loop1", "beta"},
             {"loop2", "gamma"},
             {"loop2", "delta"}
           ]

    [alpha, beta, gamma, delta] = rows

    for row <- [alpha, beta] do
      refute row["error"]
      assert is_map(row["digest"])
      assert Map.has_key?(row["digest"], "queue")
      assert is_list(row["alerts"])
      assert is_list(row["decisions"])
    end

    assert alpha["drift"]["share"] == "1/2"
    assert beta["drift"] == %{"missing" => "no drift window recorded"}
    assert alpha["forecast"]["missing"]

    for row <- [gamma, delta] do
      assert row["error"] == "loop2 unreachable: " <> @refused
    end

    assert_received {:asked, "alpha", "/srv/alpha"}
  end
end
