defmodule Lagrange.Loop.AccountStateTest do
  # protects: coding-loop/FR-1657 an account directory with no sign-in takes no
  # turn and the start tells it from a spent usage limit with its reset time;
  # coding-loop/FR-1658 the health pass raises a distinct alert for each.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, AccountState, HealthPass, HostProfile, LimitHold, Preflight}

  defmodule SignedIn do
    @moduledoc false
    def auth_status(_opts), do: :ok
  end

  defp profile!(dir) do
    path = Path.join(dir, "loop_host.exs")

    accounts = [
      [name: "one", dir: Path.join(dir, "one")],
      [name: "two", dir: Path.join(dir, "two")]
    ]

    File.write!(path, inspect(root: Path.join(dir, "host_root"), accounts: accounts))
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  defp never_signed_in!(dir) do
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, ".claude.json"), "{}")
  end

  defp sign_in!(dir) do
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, ".credentials.json"), "{}")
  end

  defp request(dir),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp turn(dir, pool) do
    test = self()

    run = fn request ->
      dir = Enum.find_value(request.env, fn {k, v} -> k == "CLAUDE_CONFIG_DIR" && v end)
      send(test, {:turn_on, dir})
      {:ok, %{events: []}}
    end

    Accounts.turn(request(dir), run,
      pool: pool,
      machine: nil,
      waiting: fn -> :ok end,
      limit_wait: 60,
      notify: &send(test, {:notify, &1})
    )
  end

  defp turned do
    receive do
      {:turn_on, dir} -> [dir | turned()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-1657/S1"
  test "an account directory with no sign-in takes no turn until it is signed in", %{dir: dir} do
    one = Path.join(dir, "one")
    two = Path.join(dir, "two")
    never_signed_in!(one)
    sign_in!(two)
    pool = Accounts.pool(profile!(dir))

    for _ <- 1..3, do: turn(dir, pool)
    assert turned() == [two, two, two]
    assert [%{"name" => "one", "dir" => ^one, "state" => "no_sign_in"}] = AccountState.unsigned()

    sign_in!(one)
    for _ <- 1..2, do: turn(dir, pool)
    assert one in turned()
    assert AccountState.unsigned() == []
  end

  @tag scenario: "coding-loop/FR-1657/S2"
  test "the start tells an account with no sign-in from one whose quota is spent", %{dir: dir} do
    one = Path.join(dir, "one")
    two = Path.join(dir, "two")
    never_signed_in!(one)
    sign_in!(two)
    until = DateTime.add(DateTime.utc_now(), 3600) |> DateTime.truncate(:second)
    LimitHold.place(two, until, "quota refused on #{two}", "loop")

    [first, second] = Preflight.sign_ins(SignedIn, [], Accounts.pool(profile!(dir)))

    assert {:no_sign_in, why} = first.status
    assert why =~ "never signed in"
    assert second.status == {:quota, "quota refused on #{two}", until}
    assert [_] = AccountState.unsigned()

    LimitHold.place(two, DateTime.add(until, 60), LimitHold.signed_out(two), "loop")

    assert {:quota, _, ^until} =
             AccountState.quota(two) |> then(&{:quota, elem(&1, 0), elem(&1, 1)})
  end

  @tag scenario: "coding-loop/FR-1657/S2"
  test "a sign-in hold is not a spent quota and a quota hold is", %{dir: dir} do
    one = Path.join(dir, "one")
    until = DateTime.add(DateTime.utc_now(), 3600) |> DateTime.truncate(:second)

    LimitHold.place(one, until, LimitHold.signed_out(one), "loop")
    assert AccountState.quota(one) == nil

    LimitHold.place(one, until, "quota refused on #{one}", "loop")
    assert {"quota refused on " <> _, ^until} = AccountState.quota(one)
  end

  @tag scenario: "coding-loop/FR-1658/S1"
  test "the health pass raises one alert for no sign-in and another for a spent quota", %{
    dir: dir
  } do
    one = Path.join(dir, "one")
    two = Path.join(dir, "two")
    never_signed_in!(one)
    [account | _] = Accounts.pool(profile!(dir))
    AccountState.record(account, AccountState.sign_in(account))
    until = DateTime.add(DateTime.utc_now(), 7200) |> DateTime.truncate(:second)
    LimitHold.place(two, until, "quota refused on #{two}", "loop")

    findings = HealthPass.findings(log: Path.join(dir, "none.tsv"), units: nil)
    by_key = Map.new(findings, &{&1.key, &1})

    assert %{cause: unsigned, act: act} = by_key["account:no_sign_in:" <> one]
    assert unsigned =~ "has no sign-in" and act =~ "claude /login"

    assert %{cause: spent} = by_key["account:quota:" <> two]
    assert spent =~ "resets at #{DateTime.to_iso8601(until)}"
    refute Map.has_key?(by_key, "account:quota:" <> one)
    refute Map.has_key?(by_key, "account:no_sign_in:" <> two)
  end
end
