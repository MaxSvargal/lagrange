defmodule Lagrange.Accounts.ConfirmAccountsAdmittedBeforeTheGateTest do
  @moduledoc """
  The `confirmed_at` backfill that ships with the confirmation gate
  (`accounts/FR-017`, Migration Plan step 1).

  Driven through `Ecto.Migrator` rather than by running the SQL by hand, so the
  migration's own `down` and `up` are what is graded -- inside the sandbox, so
  the version row it removes and restores is rolled back with everything else.

  `migration_lock: false` because the lock holds one connection for the whole
  run while the migration itself runs in a task on another, and the sandbox
  lends exactly one.

  The never-signed-in account is registered for real and then has its session
  token deleted, as the expunger does to an idle one.

  ⚠️ Its `confirm_new_user` token is kept on purpose: a backfill that took any
  token as evidence would confirm it.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Platform.TestSupport.Generators

  @version 20_260_916_153_000
  @migration Lagrange.Repo.Migrations.ConfirmAccountsAdmittedBeforeTheGate

  unless Code.ensure_loaded?(@migration) do
    Code.require_file(
      "../../../priv/repo/migrations/20260916153000_confirm_accounts_admitted_before_the_gate.exs",
      __DIR__
    )
  end

  @earlier ~N[2026-01-01 00:00:00.000000]

  @tag subject: "Lagrange.Accounts.Membership/confirms-account-held-session-acted"
  test "confirms an account that held a session or acted, and no other" do
    {with_session, _} = Generators.Accounts.user()

    {acted, _} = Generators.Accounts.user()
    drop_session_tokens!(acted)
    act_as!(acted)

    {never_in, _} = Generators.Accounts.user()
    drop_session_tokens!(never_in)

    {confirmed, _} = Generators.Accounts.user()
    set_confirmed_at!(confirmed, @earlier)

    assert Enum.all?([with_session, acted, never_in], &is_nil(confirmed_at(&1)))
    assert purposes(never_in) == ["confirm_new_user"]

    assert [@version] ==
             Ecto.Migrator.run(Repo, [{@version, @migration}], :down,
               all: true,
               log: false,
               migration_lock: false
             )

    assert Enum.all?([with_session, acted, never_in], &is_nil(confirmed_at(&1))),
           "down changed a confirmation it has no way to tell from a real one"

    assert [@version] ==
             Ecto.Migrator.run(Repo, [{@version, @migration}], :up,
               all: true,
               log: false,
               migration_lock: false
             )

    assert confirmed_at(with_session), "an account holding a session token stayed unconfirmed"
    assert confirmed_at(acted), "an account that performed an act stayed unconfirmed"

    assert is_nil(confirmed_at(never_in)),
           "an account with only a mailed confirmation token was confirmed"

    assert confirmed_at(confirmed) == @earlier, "an existing confirmation was overwritten"

    assert [@version] ==
             Ecto.Migrator.run(Repo, [{@version, @migration}], :down,
               all: true,
               log: false,
               migration_lock: false
             )

    assert confirmed_at(with_session), "down cleared a confirmation"
  end

  defp confirmed_at(user) do
    %{rows: [[value]]} =
      Repo.query!("SELECT confirmed_at FROM users WHERE id = $1", [Ecto.UUID.dump!(user.id)])

    value
  end

  defp set_confirmed_at!(user, at) do
    Repo.query!("UPDATE users SET confirmed_at = $1 WHERE id = $2", [at, Ecto.UUID.dump!(user.id)])
  end

  defp purposes(user) do
    %{rows: rows} =
      Repo.query!("SELECT purpose FROM tokens WHERE subject = $1 ORDER BY purpose", [
        subject(user)
      ])

    List.flatten(rows)
  end

  defp drop_session_tokens!(user) do
    Repo.query!("DELETE FROM tokens WHERE subject = $1 AND purpose <> 'confirm_new_user'", [
      subject(user)
    ])
  end

  defp act_as!(user) do
    Repo.query!(
      """
      INSERT INTO identity_events (record_id, occurred_at, resource, action, action_type, actor_user_id)
      VALUES (gen_random_uuid(), now(), 'Lagrange.Accounts.Membership', 'grant', 'create', $1)
      """,
      [Ecto.UUID.dump!(user.id)]
    )
  end

  defp subject(user), do: "user?id=#{user.id}"
end
