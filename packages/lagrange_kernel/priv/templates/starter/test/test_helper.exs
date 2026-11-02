alias Lagrange.Platform.Release.Template

migrations =
  LagrangeTestKit.migration_paths() ++ [Path.expand("../priv/repo/migrations", __DIR__)]

{build_dir, build_args, build_env} = Template.build(migrations, Mix.Project.deps_path())

LagrangeTestKit.start(
  migrations: migrations,
  template: Template.files(),
  build: LagrangeTestKit.Database.mix_build(build_dir, build_args, build_env),
  after: fn ->
    children =
      Lagrange.Platform.Application.children(
        MyApp.Repo,
        Application.fetch_env!(:my_app, :ash_domains),
        oban:
          Lagrange.Platform.Application.oban_config(MyApp.Repo,
            testing: :manual,
            plugins: []
          )
      )

    {:ok, _} =
      Supervisor.start_link(children -- [MyApp.Repo],
        strategy: :one_for_one,
        name: MyApp.TestSupervisor
      )
  end,
  repos: [MyApp.Repo],
  sandbox: :manual
)
