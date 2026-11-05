# Draft upstream report: an actor persister is not told the tenant of the job it loads an actor for

Upstream repository: `ash-project/ash_oban`
Kind: issue (feature gap with a security consequence; no fix exists yet)
Status: posted 2026-11-05 as https://github.com/ash-project/ash_oban/issues/230.
Owned by: `act-for-members-on-every-durable-job`, task 3.1.

## Title

`AshOban.ActorPersister.lookup/1` does not receive the job's tenant, so a persister cannot check that the stored actor still belongs to it

## Checked before writing (2026-11-05)

- The latest release on hex.pm is 0.10.3, the version we lock.
- `CHANGELOG.md` of 0.10.3 has no entry about passing the tenant to the
  persister.
- `main` on GitHub, read on 2026-11-05: `AshOban.lookup_actor/3`
  (`lib/ash_oban.ex`) and the `lookup/1` callback
  (`lib/actor_persister.ex`) are unchanged. Not fixed upstream.

## Environment

From our `mix.lock`: ash_oban 0.10.3, ash 3.37.2, oban 2.24.2.
Elixir 1.20.4, Erlang/OTP 29. The reproduction needs no database and
no running Oban instance.

## What happens

A trigger job of a resource with attribute multitenancy carries its
tenant in `args["tenant"]` and its stored actor in `args["actor"]`. The
generated worker's `perform/1` (`lib/transformers/define_schedulers.ex`,
the `perform` clause around line 1075) first calls
`AshOban.lookup_actor(args["actor"], persister, default_actor)` and only
afterwards reads `args["tenant"]`. `lookup_actor/3` calls
`persister.lookup(actor_json)`, and the behaviour has no other callback.
The signals worker (`lib/signals/worker.ex:47`) and the scheduler (which
iterates tenants and calls `lookup_actor/3` for each) do the same.

So a persister can only answer "does this user still exist", never
"may this user still act in this tenant". A user removed from a tenant
after a job was enqueued is loaded as the job's actor and acts in that
tenant when the job runs. Policies that read only the actor (not a
membership relation filtered by tenant) then authorize the action.

## Minimal reproduction

Save as `repro.exs` and run `elixir repro.exs`:

```elixir
Mix.install(
  [{:ash_oban, "0.10.3"}, {:ash, "3.37.2"}, {:oban, "2.24.2"}],
  config: [ash: [default_string_length_count: :codepoints], logger: [level: :warning]]
)

defmodule Repro.Persister do
  use AshOban.ActorPersister

  def store(%{id: id}), do: %{"id" => id}
  def store(_), do: nil

  def lookup(actor_json) do
    send(self(), {:lookup_called_with, actor_json})
    {:ok, nil}
  end
end

defmodule Repro.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered? true
  end
end

defmodule Repro.Post do
  use Ash.Resource,
    domain: Repro.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshOban]

  multitenancy do
    strategy :attribute
    attribute :tenant_id
  end

  attributes do
    uuid_primary_key :id
    attribute :tenant_id, :string, allow_nil?: false, public?: true
    attribute :processed, :boolean, default: false, public?: true
  end

  actions do
    defaults [:read, create: [:tenant_id]]

    update :process do
      change set_attribute(:processed, true)
    end
  end

  oban do
    list_tenants ["tenant-a"]

    triggers do
      trigger :process do
        action :process
        where expr(processed == false)
        actor_persister Repro.Persister
        worker_module_name Repro.Post.Worker
        scheduler_module_name Repro.Post.Scheduler
      end
    end
  end
end

post = Ash.create!(Repro.Post, %{tenant_id: "tenant-a"}, tenant: "tenant-a")

job =
  struct(Oban.Job,
    args: %{
      "primary_key" => %{"id" => post.id},
      "tenant" => "tenant-a",
      "actor" => Repro.Persister.store(%{id: "user-1"})
    },
    attempt: 1,
    max_attempts: 3
  )

IO.inspect(job.args["tenant"], label: "tenant in the job's args")
_ = Repro.Post.Worker.perform(job)

receive do
  {:lookup_called_with, json} -> IO.inspect(json, label: "lookup/1 received")
after
  0 -> IO.puts("lookup/1 was not called")
end

IO.inspect(
  AshOban.ActorPersister.behaviour_info(:callbacks),
  label: "callbacks a persister can implement"
)
```

## Expected

The persister can see the tenant the job runs in, for example through
an optional callback that `lookup_actor` prefers when the persister
exports it:

```elixir
@callback lookup(actor_json, context :: %{tenant: term(), job: Oban.Job.t()}) ::
            {:ok, actor | nil} | {:error, Ash.Error.t()}
@optional_callbacks lookup: 2
```

and the workers pass `args["tenant"]` (already in hand) to
`lookup_actor`. A persister could then return `{:error, Forbidden}` for
a user who left the tenant, and the job would not act for them.
Existing persisters with only `lookup/1` keep working.

## Actual

```
tenant in the job's args: "tenant-a"
lookup/1 received: %{"id" => "user-1"}
callbacks a persister can implement: [store: 1, lookup: 1]
```

The job runs in `tenant-a`; the persister receives only
`%{"id" => "user-1"}` and has no way to learn the tenant.

## Our workaround

`Lagrange.Accounts.ActorPersister` stores the user only and answers any
lookup without a tenant as before; membership is checked in one entry
instead, `Lagrange.Outbox.Listener.run/4`, which reads the tenant from
the action context, and a listing reports every durable listener that
does not go through it (`act-for-members-on-every-durable-job`, design
D1). Revisit date: row `lagrange_kernel / Lagrange.Accounts.ActorPersister`
of `ops/baselines/upstream_workarounds.tsv`.
