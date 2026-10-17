defmodule Axonn.Promoted.GuideThePersonAtEachDecision.GuidancePreferenceTest do
  @moduledoc """
  Promoted out of the change that added the guide panels.

  A guidance preference is the person's own (`accounts/FR-037`).

  Both people are members of one organization, so a refusal cannot come from
  the second being a stranger to it.
  """
  use Axonn.Platform.DataCase, async: true
  use ExUnitProperties

  alias Axonn.Accounts
  alias Axonn.TestSupport.Generators

  @kinds [:brief, :design_selection, :page_collection, :build]

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {holder, _password} = Generators.Accounts.user()
    {onlooker, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(holder, tenant)
    Generators.Accounts.membership(onlooker, tenant)

    %{holder: holder, onlooker: onlooker}
  end

  defp set(user, kind, muted, actor) do
    Accounts.set_guidance(%{user_id: user.id, kind: kind, muted: muted}, actor: actor)
  end

  defp records(actor), do: Accounts.guidance_preferences!(actor: actor)

  describe "nobody reads or writes another person's preference" do
    @tag subject: "Axonn.Accounts/other-person-reads-none-of"
    test "the other person reads none of them and cannot set them", ctx do
      assert {:ok, _record} = set(ctx.holder, :design_selection, true, ctx.holder)

      assert records(ctx.onlooker) == []
      assert Accounts.muted_guidance(ctx.onlooker) == MapSet.new()

      assert {:error, %Ash.Error.Forbidden{}} =
               set(ctx.holder, :design_selection, false, ctx.onlooker)

      assert {:error, %Ash.Error.Forbidden{}} = set(ctx.holder, :brief, true, ctx.onlooker)

      assert Accounts.muted_guidance(ctx.holder) == MapSet.new([:design_selection])
    end

    @tag subject: "Axonn.Accounts/write-with-no-actor-is"
    test "a write with no actor is refused", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               Accounts.set_guidance(%{user_id: ctx.holder.id, kind: :brief, muted: true})
    end
  end

  describe "no record is on, and setting twice is one record" do
    @tag subject: "Axonn.Accounts/person-with-no-record-has"
    test "a person with no record has nothing switched off", ctx do
      assert records(ctx.holder) == []
      assert Accounts.muted_guidance(ctx.holder) == MapSet.new()
    end

    @tag subject: "Axonn.Accounts/switching-one-kind-off-twice"
    test "switching one kind off twice leaves one record, off", ctx do
      assert {:ok, first} = set(ctx.holder, :build, true, ctx.holder)
      assert {:ok, second} = set(ctx.holder, :build, true, ctx.holder)

      assert first.id == second.id
      assert [%{kind: :build, muted: true}] = records(ctx.holder)
    end

    @tag subject: "Axonn.Accounts/kind-outside-four-is-refused"
    test "a kind outside the four is refused", ctx do
      assert {:error, %Ash.Error.Invalid{}} = set(ctx.holder, :toast, true, ctx.holder)
    end

    @tag subject: "Axonn.Accounts/what-is-off-is-each"
    property "what is off is each person's last answer per kind, one record per kind", ctx do
      people = %{holder: ctx.holder, onlooker: ctx.onlooker}

      check all(
              writes <-
                list_of(
                  tuple({member_of([:holder, :onlooker]), member_of(@kinds), boolean()}),
                  max_length: 12
                ),
              max_runs: 25
            ) do
        for user <- Map.values(people), kind <- @kinds, do: set(user, kind, false, user)

        for {who, kind, muted} <- writes do
          assert {:ok, _record} = set(people[who], kind, muted, people[who])
        end

        for {who, user} <- people do
          last =
            writes
            |> Enum.filter(&(elem(&1, 0) == who))
            |> Map.new(fn {_who, kind, muted} -> {kind, muted} end)

          expected = for {kind, true} <- last, into: MapSet.new(), do: kind

          assert Accounts.muted_guidance(user) == expected

          assert user
                 |> records()
                 |> Enum.frequencies_by(& &1.kind)
                 |> Map.values()
                 |> Enum.all?(&(&1 == 1))
        end
      end
    end
  end
end
