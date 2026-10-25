if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnGen.Gen.Backend do
    use Boundary, classify_to: AxonnGen
    @example "mix axonn_gen.gen.backend"
    @moduledoc """
    Gives an application its database: the Ash and AshPostgres dependencies,
    `<App>.Repo` reading the `AXONN_DB_*` environment, the `<App>.Content`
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
      %Igniter.Mix.Task.Info{group: :axonn_gen, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = AxonnGen.app(igniter)
      repo = inspect(AxonnGen.repo(igniter))
      domain = inspect(AxonnGen.domain(igniter))

      igniter
      |> wire(AxonnGen.Backend.edits(app, repo, domain))
      |> AxonnGen.create_module(AxonnGen.repo(igniter), """
      defmodule #{repo} do
        @moduledoc "This application's connection to the database its sandbox owns."

        use AshPostgres.Repo, otp_app: :#{app}

      #{AxonnGen.Extensions.repo_callbacks()}
        @impl true
        def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}
      end
      """)
      |> AxonnGen.create_once(AxonnGen.Extensions.snapshot_path(), AxonnGen.Extensions.snapshot())
      |> AxonnGen.create_module(AxonnGen.domain(igniter), """
      defmodule #{domain} do
        @moduledoc "What this application stores."

        use Ash.Domain, otp_app: :#{app}

        resources do
        end
      end
      """)
    end

    defp wire(igniter, edits) do
      Enum.reduce(edits, igniter, fn
        {:insert, path, present, pattern, replacement}, igniter ->
          AxonnGen.insert(igniter, path, present, pattern, replacement)

        {:create, path, contents}, igniter ->
          AxonnGen.create_once(igniter, path, contents)

        {:append, path, present, addition}, igniter ->
          AxonnGen.append(igniter, path, present, addition)
      end)
    end
  end
end
