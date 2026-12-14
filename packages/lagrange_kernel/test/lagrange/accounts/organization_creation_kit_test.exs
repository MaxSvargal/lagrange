defmodule Lagrange.Accounts.OrganizationCreationKit.Names do
  @moduledoc "Organization names by the rule of `Lagrange.Tenancy.TenantName`, drawn."
  import StreamData

  # Cc, Cf, Zl and Zp code points, each placed mid-name where trimming cannot reach it.
  @forbidden [0, 9, 10, 13, 27, 127, 133, 159, 0xAD, 0x600, 0x200B, 0x200E, 0x202E] ++
               [0x2028, 0x2029, 0x2060, 0xFEFF]

  def core, do: string(:alphanumeric, min_length: 1, max_length: 30)
  def hostile, do: bind(core(), fn c -> map(member_of(@forbidden), &(c <> <<&1::utf8>> <> c)) end)
  def blank, do: one_of([constant(nil), string([?\s, ?\t, ?\n, ?\r], max_length: 6)])
  def long, do: string(:alphanumeric, min_length: 121, max_length: 400)

  def not_utf8,
    do:
      map(tuple({core(), member_of([<<0xFF>>, <<0xC3>>, <<0xED, 0xA0, 0x80>>])}), fn {c, b} ->
        c <> b <> c
      end)

  def padding, do: string([?\s, ?\t], max_length: 4)

  def refused do
    one_of([
      map(hostile(), &{&1, :name_invalid_characters}),
      map(blank(), &{&1, :name_required}),
      map(long(), &{&1, :name_too_long}),
      map(not_utf8(), &{&1, :name_invalid_characters})
    ])
  end
end

defmodule Lagrange.Accounts.OrganizationCreationKitProvisionTest do
  @moduledoc "`tenancy/FR-029`: the name rule on the provisioning action, every path that stores a name."
  # protects: Lagrange.Tenancy.Tenant.provision
  use Lagrange.Examples, for: {Lagrange.Tenancy.Tenant, :provision}, async: true
  alias Lagrange.Accounts.OrganizationCreationKit.Names

  examples actor: :platform_admin do
    :control_character, [input: [name: draw(Names.hostile())]] -> {:invalid, :name}
    :blank, [input: [name: draw(Names.blank())]] -> {:invalid, :name}
    :over_length, [input: [name: draw(Names.long())]] -> {:invalid, :name}
    :not_utf8, [input: [name: draw(Names.not_utf8())]] -> {:invalid, :name}
    :at_length, [input: [name: String.duplicate("x", 120)]] -> :ok
    :padded, [input: [name: "  padded-name  "], expect: %{name: "padded-name"}] -> :ok
  end

  @tag skip:
         "kit gap: the platform ExamplesProduct cannot build an :operator actor (operators_house_tenant_id_index)"
  example :by_operator do
    actor :operator
    input(name: "operator-org")
  end
end

defmodule Lagrange.Accounts.OrganizationCreationKitTest do
  @moduledoc "Self-serve organization creation (017 `FR-045`-`FR-055`), on the kit."
  # protects: Lagrange.Accounts.OrganizationCreation
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties
  import LagrangeTestKit.Events
  import LagrangeTestKit.Refusals
  import LagrangeTestKit.Seed, only: [seed!: 2]
  import Lagrange.Platform.TestSupport.Helpers, only: [stored_tenant: 1]
  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.OrganizationCreation, as: OC
  alias Lagrange.Accounts.OrganizationCreationKit.Names
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Tenant

  @org [:lagrange, :accounts, :organization]
  @bound OC.organizations_per_account()
  @tag subject:
         "Lagrange.Accounts.OrganizationCreation/a-refused-name-is-refused-with-its-reason-emits-refused-and"
  property "a refused name is refused with its reason, emits :refused and stores nothing" do
    user = user()
    before = count()
    listen(@org ++ [:refused])

    check all({name, reason} <- Names.refused(), max_runs: 40) do
      assert OC.refusal(elem(OC.create(user, name), 1)) == reason
      assert_event(@org ++ [:refused], %{reason: ^reason})
    end

    assert count() == before
  end

  @tag subject:
         "Lagrange.Accounts.OrganizationCreation/a-padded-name-founds-once-its-trimmed-form-re-enters-the-sam"
  property "a padded name founds once; its trimmed form re-enters the same organization" do
    check all(
            core <- Names.core(),
            left <- Names.padding(),
            right <- Names.padding(),
            max_runs: 8
          ) do
      user = user()
      name = "#{core}-#{System.unique_integer([:positive])}"
      listen([@org ++ [:created], @org ++ [:existing]])
      assert {:ok, %{tenant: first, founded?: true}} = OC.create(user, left <> name <> right)
      assert {:ok, %{tenant: again, founded?: false}} = OC.create(user, name)
      assert {first.id, first.name, count(name), memberships(user)} == {again.id, name, 1, 1}
      {uid, tid} = {user.id, first.id}
      assert_event(@org ++ [:created], %{user_id: ^uid, tenant_id: ^tid})
      assert_event(@org ++ [:existing], %{user_id: ^uid, tenant_id: ^tid})
      refute_event(@org ++ [:created], _, 0)
    end
  end

  @tag subject:
         "Lagrange.Accounts.OrganizationCreation/founding-writes-both-rows-linked-active-and-bindable-an-anon"
  test "founding writes both rows, linked, active and bindable; an anonymous caller writes nothing" do
    user = user()
    assert {:ok, %{tenant: tenant, membership: membership}} = OC.create(user, name())
    assert %{state: :active} = stored_tenant(tenant.id)
    assert member(user, tenant).id == membership.id
    assert {:ok, scope} = Accounts.Binding.bind(user, tenant.id)
    assert Lagrange.Scope.tenant_id(scope) == tenant.id
    before = count()
    assert {:error, error} = OC.create(nil, name())
    assert {OC.refusal(error), count()} == {:not_authenticated, before}
    assert {:ok, _} = OC.create(user, String.duplicate("y", OC.name_max_length()))

    assert OC.refusal(elem(OC.create(user, String.duplicate("y", OC.name_max_length() + 1)), 1)) ==
             :name_too_long
  end

  @tag subject:
         "Lagrange.Accounts.OrganizationCreation/a-stranger-founds-their-own-under-a-taken-name-a-torn-down-o"
  test "a stranger founds their own under a taken name; a torn-down organization costs nothing" do
    [owner, stranger] = users(2)
    name = name()
    assert {:ok, %{tenant: tenant}} = OC.create(owner, name)
    assert {:ok, %{tenant: own, founded?: true}} = OC.create(stranger, name)
    refute own.id == tenant.id or member(stranger, tenant)

    gone = seed_tenant(stranger, name(), state: :offboarding)
    assert OC.refusal(elem(OC.create(stranger, gone.name), 1)) == :tenant_offboarding
    refute member(stranger, gone)
  end

  describe "races (FR-047)" do
    @describetag timeout: 120_000
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/accounts-racing-with-distinct-names-each-get-their-own-organ"
    test "accounts racing with distinct names each get their own organization only" do
      created = race(users(3), fn user -> {user, OC.create(user, name())} end)
      ids = for {_user, {:ok, %{tenant: t}}} <- created, do: t.id
      assert length(Enum.uniq(ids)) == 3

      for {user, {:ok, %{tenant: t}}} <- created do
        assert {:ok, [%{tenant_id: id}]} = Accounts.memberships_for_user(user.id, actor: user)
        assert id == t.id
        for other <- ids, other != t.id, do: refute(member(user, %{id: other}))
      end
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/one-account-racing-itself-founds-one-organization-and-leaves"
    test "one account racing itself founds one organization and leaves nothing partial" do
      {user, name} = {user(), name()}
      results = race(List.duplicate(user, 5), &OC.create(&1, name))
      wins = for {:ok, created} <- results, do: created

      assert wins |> Enum.map(& &1.tenant.id) |> Enum.uniq() |> length() == 1
      assert Enum.count(wins, & &1.founded?) == 1
      for {:error, e} <- results, do: assert(OC.refusal(e) == :organization_provisioning)
      assert {count(name), memberships(user)} == {1, 1}
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/strangers-racing-for-one-name-each-found-their-own"
    test "strangers racing for one name each found their own" do
      {accounts, name} = {users(3), name()}
      results = race(accounts, fn user -> {user, OC.create(user, name)} end)
      assert [_, _, _] = wins = for({user, {:ok, %{tenant: t}}} <- results, do: {user, t})
      assert count(name) == 3
      for {u, t} <- wins, {o, _} <- wins, o.id != u.id, do: refute(member(o, t))
    end
  end

  describe "the founding bound (FR-049)" do
    @describetag timeout: 180_000
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/past-the-bound-create-2-and-provision-refuse-writing-nothing"
    test "past the bound create/2 and :provision refuse, writing nothing" do
      user = user()
      for _ <- 1..@bound, do: assert({:ok, _} = OC.create(user, name()))
      before = count()
      assert OC.refusal(elem(OC.create(user, name()), 1)) == :organization_limit_reached
      direct = Tenancy.provision_tenant(name(), %{created_by_id: user.id}, authorize?: false)

      assert Exception.message(assert_invalid(direct, field: :created_by_id)) =~
               "most organizations"

      assert count() == before
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/at-the-bound-an-account-re-enters-its-own-name-and-reclaims"
    test "at the bound an account re-enters its own name and reclaims its own wreckage" do
      user = user()
      names = for _ <- 1..@bound, do: name()
      for n <- names, do: assert({:ok, _} = OC.create(user, n))
      assert {:ok, %{founded?: false, tenant: %{name: last}}} = OC.create(user, List.last(names))
      assert last == List.last(names)

      wrecked = user()
      wrecks = for _ <- 1..@bound, do: strand(wrecked)
      assert {:ok, %{founded?: true, tenant: t}} = OC.create(wrecked, hd(wrecks).name)
      assert {:ok, _} = OC.create(wrecked, name())
      assert stored_tenant(t.id).state == :active and member(wrecked, t)
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/operator-provisions-and-memberships-do-not-count-against-the"
    test "operator provisions and memberships do not count against the bound" do
      for _ <- 1..(@bound + 2),
          do: assert({:ok, _} = Tenancy.provision_tenant(name(), %{}, authorize?: false))

      [founder, guest] = users(2)
      assert {:ok, %{tenant: t}} = OC.create(founder, name())
      Accounts.grant_membership!(guest.id, t.id, authorize?: false)
      for _ <- 1..@bound, do: assert({:ok, _} = OC.create(guest, name()))
    end
  end

  describe "wreckage (FR-052)" do
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/the-stranding-account-reclaims-the-name-a-stranger-leaves-th"
    test "the stranding account reclaims the name; a stranger leaves the wreck to the sweep" do
      [user, stranger] = users(2)
      wreck = strand(user)
      assert {:ok, %{tenant: own}} = OC.create(stranger, wreck.name)
      refute own.id == wreck.id or is_nil(stored_tenant(wreck.id))

      schemas = schema_count()
      assert {:ok, %{tenant: t}} = OC.create(user, wreck.name)
      refute t.id == wreck.id

      assert {stored_tenant(wreck.id), stored_tenant(t.id).state, schemas} ==
               {nil, :active, schema_count()}

      assert member(user, t) && count(wreck.name) == 2

      other = strand(user)
      sweep()
      assert is_nil(stored_tenant(other.id))
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/a-provision-that-returned-releases-its-claim-and-creates-no"
    test "a provision that returned releases its claim and creates no schema" do
      user = user()
      schemas = schema_count()
      {:ok, row} = Tenancy.provision_tenant(name(), %{created_by_id: user.id}, authorize?: false)
      assert {stored_tenant(row.id).provision_claim_expires_at, schema_count()} == {nil, schemas}
      assert Tenancy.Stranded.abandoned_provision?(backdate(row))
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/a-live-provision-fresh-or-claimed-is-neither-reclaimed-activ"
    test "a live provision, fresh or claimed, is neither reclaimed, activated, swept nor discarded" do
      [user, stranger] = users(2)
      fresh = seed_tenant(user, name(), inserted_at: DateTime.utc_now())

      claimed =
        seed_tenant(user, name(),
          provision_claim_expires_at: DateTime.add(DateTime.utc_now(), 600)
        )

      assert {:ok, %{tenant: own}} = OC.create(stranger, fresh.name)
      refute own.id == fresh.id

      for live <- [fresh, claimed] do
        assert OC.refusal(elem(OC.create(user, live.name), 1)) == :organization_provisioning
      end

      sweep()

      for live <- [fresh, claimed] do
        assert {:error, _} = Tenancy.discard_stranded_tenant(live, actor: user, authorize?: false)
        assert stored_tenant(live.id).state == :provisioning
      end
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/reconciliation-sees-every-wreck-with-or-without-an-actor-and"
    test "reconciliation sees every wreck, with or without an actor, and reports it on its timer" do
      wreck = strand(user())
      listen(Tenancy.Telemetry.events())

      for opts <- [[], [authorize?: false]] do
        assert {:ok, rows} = Tenancy.stranded_tenants(opts)
        assert wreck.id in Enum.map(rows, & &1.id)
      end

      assert :ok = Tenancy.Workers.TenancyReconciler.perform(%Oban.Job{args: %{}})
      id = wreck.id

      assert {_, %{conditions: conditions}} =
               assert_event([:lagrange, :tenancy, :tenant_stranded], %{tenant_id: ^id})

      assert :provisioning_did_not_finish in conditions
      assert {%{stranded_tenants: n}, _} = assert_event([:lagrange, :tenancy, :reconciled])
      assert n >= 1
    end
  end

  describe "discarding a stranded tenant (FR-055)" do
    for {label, actor, setup} <- [
          {"inside the grace window", :owner, :fresh},
          {"not provisioning", :owner, :active},
          {"with a member", :owner, :member},
          {"without an actor", nil, :stranded},
          {"by another account", :stranger, :stranded}
        ] do
      @tag subject: "Lagrange.Accounts.OrganizationCreation/refuses-a-tenant-label"
      test "refuses a tenant #{label}" do
        [user, stranger] = users(2)
        row = row(unquote(setup), user)
        actor = %{owner: user, stranger: stranger, nil: nil}[unquote(actor)]
        assert {:error, _} = Tenancy.discard_stranded_tenant(row, actor: actor, authorize?: false)
        refute is_nil(stored_tenant(row.id))
      end
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/goes-through-for-its-owner-attributed-and-for-the-platform-s"
    test "goes through for its owner, attributed, and for the platform sweep" do
      user = user()
      listen(Tenancy.Telemetry.events())
      [mine, any] = [strand(user), strand(user)]
      assert :ok = Tenancy.discard_stranded_tenant(mine, actor: user, authorize?: false)
      id = user.id
      assert_event([:lagrange, :tenancy, :transitioned], %{event: :discarded, actor_id: ^id})
      sweeper = %{id: :tenancy_reconciler, platform_admin?: true}
      assert :ok = Tenancy.discard_stranded_tenant(any, actor: sweeper, authorize?: false)
      assert {stored_tenant(mine.id), stored_tenant(any.id)} == {nil, nil}
    end
  end

  @tag subject:
         "Lagrange.Accounts.OrganizationCreation/an-infrastructure-failure-emits-failed-naming-its-wreck-whic"
  test "an infrastructure failure emits :failed naming its wreck, which the sweep frees (FR-048)" do
    ghost = %Accounts.User{id: Ash.UUID.generate()}
    name = name()
    listen([@org ++ [:refused], @org ++ [:failed]])
    assert {:error, error} = OC.create(ghost, name)
    assert is_nil(OC.refusal(error))

    assert {_, metadata} = assert_event(@org ++ [:failed], %{stage: :adoption_failed, user_id: _})
    assert metadata.user_id == ghost.id and not Map.has_key?(metadata, :name)
    wreck = Ash.read_one!(Ash.Query.filter(Tenant, name == ^name), authorize?: false)
    assert metadata.tenant_id == wreck.id
    refute_event(@org ++ [:refused], _, 0)

    backdate(wreck)
    assert wreck.id in Enum.map(elem(Tenancy.stranded_tenants(), 1), & &1.id)
    sweep()
    assert {:ok, %{tenant: t}} = OC.create(user(), name)
    refute t.id == wreck.id
  end

  defp user, do: elem(Generators.Accounts.user(), 0)
  defp users(n), do: for(_ <- 1..n, do: user())
  defp name, do: "org-#{System.unique_integer([:positive])}"

  defp race(inputs, fun) do
    inputs
    |> Task.async_stream(fun, timeout: :infinity, max_concurrency: length(inputs))
    |> Enum.map(fn {:ok, result} -> result end)
  end

  defp seed_tenant(user, name, attrs) do
    defaults = [name: name, created_by_id: user.id, state: :provisioning, inserted_at: hour_ago()]
    seed!(Tenant, Map.new(Keyword.merge(defaults, attrs)))
  end

  defp strand(user), do: seed_tenant(user, name(), [])

  defp row(:fresh, user), do: seed_tenant(user, name(), inserted_at: DateTime.utc_now())
  defp row(:active, user), do: seed_tenant(user, name(), state: :active)
  defp row(:stranded, user), do: strand(user)

  defp row(:member, user) do
    row = strand(user)
    Accounts.grant_membership!(user.id, row.id, authorize?: false)
    row
  end

  defp hour_ago, do: DateTime.add(DateTime.utc_now(), -3_600)

  defp backdate(tenant) do
    Repo.query!(
      "UPDATE tenants SET inserted_at = inserted_at - interval '1 hour' WHERE id = $1",
      [
        Ecto.UUID.dump!(tenant.id)
      ]
    )

    stored_tenant(tenant.id)
  end

  defp sweep do
    assert :ok = Tenancy.Workers.TenancyReconciler.perform(%Oban.Job{args: %{}})
    Oban.drain_queue(queue: :tenancy_reconcile)
  end

  defp member(user, tenant) do
    Accounts.Membership
    |> Ash.Query.filter(user_id == ^user.id and tenant_id == ^tenant.id)
    |> Ash.read_one!(authorize?: false)
  end

  defp memberships(user),
    do: length(elem(Accounts.memberships_for_user(user.id, authorize?: false), 1))

  defp count, do: length(Ash.read!(Tenant, authorize?: false))

  defp count(name),
    do: length(Ash.read!(Ash.Query.filter(Tenant, name == ^name), authorize?: false))

  defp schema_count do
    %{rows: [[n]]} =
      Repo.query!("SELECT count(*) FROM pg_namespace WHERE nspname LIKE 'tenant\\_%'")

    n
  end
end
