if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnKit.Gen.Backend do
    @example "mix axonn_kit.gen.backend"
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
      %Igniter.Mix.Task.Info{group: :axonn_kit, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = AxonnKit.app(igniter)
      repo = inspect(AxonnKit.repo(igniter))
      domain = inspect(AxonnKit.domain(igniter))

      igniter
      |> wire(AxonnKit.Backend.edits(app, repo, domain))
      |> AxonnKit.create_module(AxonnKit.repo(igniter), """
      defmodule #{repo} do
        @moduledoc "This application's connection to the database its sandbox owns."

        use AshPostgres.Repo, otp_app: :#{app}

      #{AxonnKit.Extensions.repo_callbacks()}
        @impl true
        def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}
      end
      """)
      |> AxonnKit.create_once(AxonnKit.Extensions.snapshot_path(), AxonnKit.Extensions.snapshot())
      |> AxonnKit.create_module(AxonnKit.domain(igniter), """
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
          AxonnKit.insert(igniter, path, present, pattern, replacement)

        {:create, path, contents}, igniter ->
          AxonnKit.create_once(igniter, path, contents)

        {:append, path, present, addition}, igniter ->
          AxonnKit.append(igniter, path, present, addition)
      end)
    end
  end
end
