defmodule Axonn.Platform.Application do
  @moduledoc "The processes every product starts, in order (`platform/FR-052`)."

  @doc """
  The children of a product whose repo is `repo` and whose Ash domains are
  `domains`.

  Options: `:oban`, the Oban config (default `[repo: repo]`), and
  `:otp_app`, the app whose resources authenticate (default the repo's).
  """
  @spec children(module(), [module()], keyword()) :: [
          Supervisor.child_spec() | {module(), term()} | module()
        ]
  def children(repo, domains, opts \\ []) do
    oban = Keyword.get_lazy(opts, :oban, fn -> [repo: repo] end)
    otp_app = Keyword.get_lazy(opts, :otp_app, fn -> repo.config()[:otp_app] end)

    [
      repo,
      {Phoenix.PubSub, name: Axonn.Platform.Config.pubsub()},
      {Task.Supervisor, name: Axonn.TaskSupervisor},
      {Oban, AshOban.config(domains, oban)},
      Axonn.Platform.Supervisor,
      Axonn.Engine.Supervisor,
      Axonn.ModelAccess.Supervisor,
      Supervisor.child_spec({Task, &resume_interrupted_steps/0},
        id: :resume_interrupted_steps,
        restart: :temporary
      ),
      {AshAuthentication.Supervisor, [otp_app: otp_app]}
    ]
  end

  defp resume_interrupted_steps do
    if Axonn.Config.get_env(:axonn, :resume_interrupted_steps?, true),
      do: Axonn.Engine.Flow.Resume.interrupted()
  end
end
