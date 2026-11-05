{:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex])
repo = Lagrange.Loop.Repo
_ = repo.__adapter__().storage_up(repo.config())
{:ok, _} = repo.start_link()

Ecto.Migrator.run(repo, [Path.expand("../priv/repo/migrations", __DIR__)], :up,
  all: true,
  log: false
)

LagrangeTestKit.start(repos: [repo], sandbox: :manual)
