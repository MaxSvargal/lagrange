defmodule Lagrange.Platform.Test.Authority do
  @moduledoc """
  A `Lagrange.Accounts.Authority` whose answers a test sets per actor and
  action (`accounts/FR-056` to `FR-058`), and the product that names it.

  `answer/3` stores what `allow?/4` gives an actor for an action: `true`,
  `false`, `:raise`, `:exit` or any other term, returned as is.
  Unset answers `true`. `on_grant/2` stores what `granted/3` does for a
  user: `:owner` writes a `TenantNote` naming the user in the grant's
  transaction and answers `:ok`, `:fail` writes it and then fails.
  `calls/0` lists every `allow?/4` call the calling test's actors made.

  `sign_in/3` stores the organization's answer to `admit/2` or
  `judge_password/2` (`accounts/FR-060`, `FR-061`): `admit` takes
  `:admit`, `:change_password`, `{:refuse, message}` or `:raise`, and may
  be set for one user as `{:user, user_id, answer}`, or per user as a map
  of user ids to answers, `:admit` for a user it does not name; `judge_password`
  takes a minimum length or `:raise` and records each call for `judge_calls/1`, and
  `idle_after` a `Duration` (`accounts/FR-062`).
  Unset, each keeps the platform's behaviour.
  """
  @behaviour Lagrange.Accounts.Authority

  @table __MODULE__

  @doc "Creates the answer table once for the whole run."
  def start do
    # Owned by an unlinked process of its own: a test module's `setup_all`
    # process ends with the module, and the table would go with it while
    # another async module still reads it.
    case Agent.start(&make_table/0, name: __MODULE__.Owner) do
      {:ok, _owner} -> :ok
      {:error, {:already_started, _owner}} -> :ok
    end
  end

  defp make_table,
    do: :ets.new(@table, [:named_table, :public, :bag, read_concurrency: true])

  def answer(actor, action, answer) do
    :ets.delete(@table, {:answer, actor.id, action})
    :ets.insert(@table, {{:answer, actor.id, action}, answer})
  end

  def on_grant(user, what) do
    :ets.delete(@table, {:grant, user.id})
    :ets.insert(@table, {{:grant, user.id}, what})
  end

  def sign_in(organization_id, callback, answer) do
    key = {:sign_in, organization_id, callback}
    :ets.delete(@table, key)
    :ets.insert(@table, {key, answer})
  end

  def calls(actor), do: for({_, call} <- :ets.lookup(@table, {:call, actor.id}), do: call)

  @impl true
  def allow?(actor, organization, action, target) do
    :ets.insert(@table, {{:call, actor.id}, {organization, action, target}})

    case :ets.lookup(@table, {:answer, actor.id, action}) do
      [] -> true
      [{_, :raise} | _] -> raise "refused by the test authority"
      [{_, :exit} | _] -> exit(:refused)
      [{_, answer} | _] -> answer
    end
  end

  @impl true
  def admit(user, organization) do
    :ets.insert(@table, {{:admit_call, user.id}, organization})

    case sign_in_answer(organization, :admit) do
      nil -> :admit
      {:user, user_id, answer} when user_id == user.id -> answer
      {:user, _other, _answer} -> :admit
      %{} = answers -> Map.get(answers, user.id, :admit)
      :raise -> raise "refused by the test authority"
      answer -> answer
    end
  end

  def judge_calls(organization),
    do: for({_, password} <- :ets.lookup(@table, {:judge_call, organization}), do: password)

  def admit_calls(user),
    do: for({_, call} <- :ets.lookup(@table, {:admit_call, user.id}), do: call)

  @impl true
  def judge_password(password, organization) do
    :ets.insert(@table, {{:judge_call, organization}, password})

    case sign_in_answer(organization, :judge_password) do
      nil -> :ok
      :raise -> raise "refused by the test authority"
      min when byte_size(password) >= min -> :ok
      min -> {:error, "must be at least #{min} characters in this organization"}
    end
  end

  @impl true
  def idle_after(organization) do
    case sign_in_answer(organization, :idle_after) do
      nil -> :never
      :raise -> raise "refused by the test authority"
      answer -> answer
    end
  end

  defp sign_in_answer(organization, callback) do
    case :ets.lookup(@table, {:sign_in, organization, callback}) do
      [] -> nil
      [{_, answer} | _] -> answer
    end
  end

  @impl true
  def granted(membership, via, _changeset) do
    case :ets.lookup(@table, {:grant, membership.user_id}) do
      [] ->
        :ok

      [{_, what} | _] ->
        Lagrange.Platform.TestSupport.Notes.create_note!("#{via}:#{membership.user_id}",
          tenant: membership.tenant_id,
          authorize?: false
        )

        if what == :fail, do: {:error, :role_not_written}, else: :ok
    end
  end
end

defmodule Lagrange.Platform.Test.AuthorityProduct do
  @moduledoc "A product naming `Lagrange.Platform.Test.Authority` (`accounts/FR-056`)."
  use Lagrange.Product

  identity do
    name("Fixture")
    currency(:usd)
    authority(Lagrange.Platform.Test.Authority)
  end
end
