{:ok, _started} =
  Supervisor.start_link([KitTest.Endpoint, {LagrangeTestKit.Shares, resources: [kit_port: 1]}],
    strategy: :one_for_one
  )

LagrangeTestKit.start(
  repos: [KitTest.Repo],
  migrations: [],
  after: fn ->
    Ecto.Adapters.SQL.query!(
      KitTest.Repo,
      "CREATE TABLE IF NOT EXISTS kit_subscribers (id bigserial PRIMARY KEY, email text NOT NULL)",
      []
    )
  end,
  sandbox: :manual
)
