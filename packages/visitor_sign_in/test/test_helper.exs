case System.get_env("DATABASE_URL") do
  nil ->
    ExUnit.start(exclude: [:database])

  url ->
    Application.put_env(:visitor_sign_in, VisitorSignIn.Test.Repo,
      url: url,
      pool: Ecto.Adapters.SQL.Sandbox
    )

    _ = Ecto.Adapters.Postgres.storage_up(Ecto.Repo.Supervisor.parse_url(url))
    {:ok, _} = VisitorSignIn.Test.Repo.start_link()

    Ecto.Migrator.run(VisitorSignIn.Test.Repo, [{1, VisitorSignIn.Store.Ecto.Migration}], :up,
      all: true,
      log: false
    )

    Ecto.Adapters.SQL.Sandbox.mode(VisitorSignIn.Test.Repo, :manual)
    ExUnit.start()
end
