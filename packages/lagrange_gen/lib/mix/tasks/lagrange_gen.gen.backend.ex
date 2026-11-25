if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Backend do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.backend"
    @moduledoc """
    Gives an application its database: the Ash and AshPostgres dependencies,
    `<App>.Repo` reading the `LAGRANGE_DB_*` environment, the `<App>.Content`
    domain, the repo in the supervision tree, and the test sandbox. An
    application that already has them is left as it is.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds the repo, the content domain and their configuration"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = LagrangeGen.app(igniter)
      repo = inspect(LagrangeGen.repo(igniter))
      domain = inspect(LagrangeGen.domain(igniter))

      igniter
      |> wire(LagrangeGen.Backend.edits(app, repo, domain))
      |> LagrangeGen.create_module(LagrangeGen.repo(igniter), """
      defmodule #{repo} do
        @moduledoc "This application's connection to the database its sandbox owns."

        use AshPostgres.Repo, otp_app: :#{app}

      #{LagrangeGen.Extensions.repo_callbacks()}
        @impl true
        def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}
      end
      """)
      |> LagrangeGen.create_once(
        LagrangeGen.Extensions.snapshot_path(),
        LagrangeGen.Extensions.snapshot()
      )
      |> LagrangeGen.create_module(LagrangeGen.domain(igniter), """
      defmodule #{domain} do
        @moduledoc "What this application stores."

        use Boundary, top_level?: true, exports: []
        use Ash.Domain, otp_app: :#{app}

        resources do
        end
      end
      """)
    end

    defp wire(igniter, edits) do
      Enum.reduce(edits, igniter, fn
        {:insert, path, present, pattern, replacement}, igniter ->
          LagrangeGen.insert(igniter, path, present, pattern, replacement)

        {:create, path, contents}, igniter ->
          LagrangeGen.create_once(igniter, path, contents)

        {:append, path, present, addition}, igniter ->
          LagrangeGen.append(igniter, path, present, addition)
      end)
    end
  end
end
