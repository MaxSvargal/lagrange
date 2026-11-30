defmodule Gatehouse.OpenSpec.LandPolicyTest do
  # protects: coding-loop/FR-1967 - one check policy decides when main is proved
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Land.Train

  defp entry(name, at) do
    %{
      "branch" => "lane/" <> name,
      "head" => "h-" <> name,
      "queued" => ~U[2026-11-30 10:00:00Z] |> DateTime.add(at) |> DateTime.to_iso8601()
    }
  end

  defp names(entries), do: Enum.map(entries, &String.replace_prefix(&1["branch"], "lane/", ""))

  # Records every call in order: check (prove), land and after.
  defp recorder do
    {:ok, log} = Agent.start_link(fn -> [] end)
    rec = fn kind -> fn train -> Agent.update(log, &[{kind, names(train)} | &1]) end end

    {log,
     [
       prove: fn train ->
         rec.(:check).(train)
         :green
       end,
       land: fn train -> rec.(:land).(train) end,
       after: fn train -> rec.(:after).(train) end
     ]}
  end

  defp calls(log), do: log |> Agent.get(& &1) |> Enum.reverse()

  @tag scenario: "coding-loop/FR-1967/S1"
  test "with prove: :after each batch lands, then goes to the prove of main, and the next batch checks at once" do
    queue = for {n, i} <- Enum.with_index(~w(a b c d)), do: entry(n, i)
    {log, fns} = recorder()

    result =
      Train.drain(queue, Train.settings(max_lanes: 2, check: :affected, prove: :after), fns)

    assert calls(log) == [
             {:check, ~w(a b)},
             {:land, ~w(a b)},
             {:after, ~w(a b)},
             {:check, ~w(c d)},
             {:land, ~w(c d)},
             {:after, ~w(c d)}
           ]

    assert names(result.landed) == ~w(a b c d)
  end

  @tag scenario: "coding-loop/FR-1967/S3"
  test "the default policy proves before landing and calls no prove of main" do
    queue = [entry("a", 0), entry("b", 1)]
    {log, fns} = recorder()

    settings = Train.settings([])
    assert settings.check == :full and settings.prove == :before

    Train.drain(queue, settings, fns)

    assert calls(log) == [{:check, ~w(a b)}, {:land, ~w(a b)}]
  end

  test "an unknown policy value is refused" do
    assert_raise ArgumentError, ~r/land: \[prove:\] must be one of/, fn ->
      Train.settings(prove: :later)
    end
  end
end
