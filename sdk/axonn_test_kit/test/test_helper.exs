_ = Ecto.Adapters.Postgres.storage_up(KitTest.Repo.config())

{:ok, _started} =
  Supervisor.start_link([KitTest.Repo, KitTest.Endpoint], strategy: :one_for_one)

Ecto.Adapters.SQL.query!(
  KitTest.Repo,
  "CREATE TABLE IF NOT EXISTS kit_subscribers (id bigserial PRIMARY KEY, email text NOT NULL)",
  []
)

Axonn.TestKit.start(repos: [KitTest.Repo], sandbox: :manual)
