config = SecondProduct.Repo.config()
_ = Ecto.Adapters.Postgres.storage_up(config)

{:ok, _started} =
  Supervisor.start_link([SecondProduct.Repo, SecondProduct.Endpoint], strategy: :one_for_one)

Ecto.Migrator.run(SecondProduct.Repo, :up, all: true, log: false)

LagrangeTestKit.start(repos: [SecondProduct.Repo], sandbox: :manual)
