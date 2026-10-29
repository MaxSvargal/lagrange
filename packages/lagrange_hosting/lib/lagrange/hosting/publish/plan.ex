defmodule Lagrange.Hosting.Publish.Plan do
  @moduledoc """
  What a publish is about to do, read before anything is admitted: the world
  the phases run in (`world/1`) and the plan over it (`plan/1`) -- the
  artifact to ship, reused when the source has not moved since the last
  build (`reusable_artifact/3`), and the migrations it carries.

  Reads only. Nothing here writes a deployment row; admission and the walk
  are `Lagrange.Hosting.Workers.DeploymentWorker`'s.
  """

  alias Lagrange.Hosting.Schema
  alias Lagrange.Hosting
  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.Publish.MigrationClassifier
  alias Lagrange.Hosting.Publish.TierClassifier
  alias Lagrange.Hosting.Registry
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Workspace.Session
  alias Lagrange.Hosting.Actor

  require Ash.Query
  require Logger

  @doc false
  def world(args) do
    %{
      "environment_id" => environment_id,
      "source_environment_id" => source_environment_id,
      "project_id" => project_id,
      "tenant_id" => tenant_id
    } = args

    with {:ok, scope} <- Lagrange.Scope.for_tenant(tenant_id),
         actor = Actor.build(scope),
         {:ok, target} <- Hosting.get_environment(environment_id, actor: actor),
         {:ok, source} <- Hosting.get_environment(source_environment_id, actor: actor),
         {:ok, target_workspace} <- workspace(tenant_id, environment_id),
         {:ok, source_workspace} <- workspace(tenant_id, source_environment_id) do
      {:ok,
       %{
         scope: scope,
         actor: actor,
         tenant_id: tenant_id,
         project_id: project_id,
         target: target,
         source: source,
         target_workspace: target_workspace,
         source_workspace: source_workspace,
         commit: args["commit_sha"]
       }}
    end
  end

  defp workspace(tenant_id, environment_id) do
    Lagrange.Hosting.Product.impl().workspace(tenant_id, environment_id)
  end

  # Read entirely from the source workspace and from the target's existing
  # pin. Nothing is transferred here and no DDL runs: a publish that is
  # going to be refused at admission must be refused before it has touched
  # the target, and the tier is an input to the record the refusal is
  # written on.
  @doc false
  def plan(world) do
    with {:ok, commit, tree} <- source(world),
         {:ok, mechanism} <- target_mechanism(world),
         {:ok, previous} <- pinned_artifact(world),
         {:ok, changes} <- changes_since(world, previous) do
      {tier, reason} = TierClassifier.classify(mechanism, changes)

      with {:ok, artifact} <- artifact(world, commit, tree) do
        {:ok,
         %{
           commit: commit,
           tree: tree,
           mechanism: mechanism,
           previous: previous,
           artifact: artifact,
           tier: tier,
           tier_reason: reason
         }}
      end
    end
  end

  @doc "The plan of an admitted deployment, read back from its row."
  @spec admitted(map(), struct()) :: {:ok, map()} | {:error, term()}
  def admitted(world, deployment) do
    with {:ok, artifact} <- Ash.get(Artifact, deployment.artifact_ref, actor: world.actor),
         {:ok, previous} <- previous(world, deployment.previous_artifact_ref),
         {:ok, mechanism} <- target_mechanism(world) do
      {:ok,
       %{
         commit: artifact.source_commit_sha,
         tree: artifact.tree_sha,
         mechanism: mechanism,
         previous: previous,
         artifact: artifact,
         tier: deployment.tier,
         tier_reason: deployment.tier_reason
       }}
    end
  end

  defp previous(_world, nil), do: {:ok, nil}

  defp previous(world, artifact_ref) do
    case Ash.get(Artifact, artifact_ref, actor: world.actor) do
      {:ok, artifact} -> {:ok, artifact}
      {:error, _absent} -> {:ok, nil}
    end
  end

  defp source(%{commit: commit} = world) when is_binary(commit) do
    with {:ok, tree} <- Repository.tree(world.source_workspace, commit), do: {:ok, commit, tree}
  end

  defp source(world) do
    capture(world.source_workspace)

    with {:ok, commit} <- Repository.head(world.source_workspace),
         {:ok, tree} <- Repository.tree(world.source_workspace),
         do: {:ok, commit, tree}
  end

  # ⚠️ The press publishes what the preview serves, so uncommitted agent edits
  # are checkpointed first. A failed capture is logged and dropped, as
  # the product's workspace does: HEAD is still worth publishing.
  defp capture(root) do
    case Session.checkpoint(root, Repository.platform_author()) do
      {:ok, _commit} -> :ok
      :unchanged -> :ok
      other -> Logger.warning("publish could not capture #{root} first: #{inspect(other)}")
    end
  end

  # ⚠️ Reused, not rebuilt, when the tree is unchanged, keyed on the tree: a
  # re-checkpoint gives a new commit for identical content.
  #
  # ⚠️ Built before the row opens: `Deployment`'s `artifact_ref` is not
  # nullable, so even an admission refusal names what was refused.
  defp artifact(world, commit, tree) do
    case reusable_artifact(world.actor, world.project_id, tree) do
      {:ok, nil} -> build_artifact(world, commit, tree)
      {:ok, artifact} -> {:ok, artifact}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  The artifact this project has already built for `tree_sha`, or `nil`.

  Public so the deployment tests can exercise this
  reuse decision directly.
  """
  # ⚠️ `Ash.read/2` takes no `:arguments`; the query builds them. A failed
  # read is an error, never "nothing built for this tree".
  def reusable_artifact(actor, project_id, tree_sha) do
    # The tree is filtered in the query, not by `Enum.find/2` over every artifact
    # the project ever built.
    Artifact
    |> Ash.Query.for_read(:for_project, %{project_ref: project_id}, actor: actor)
    |> Ash.Query.filter(tree_sha == ^tree_sha)
    |> Ash.Query.limit(1)
    |> Ash.read_one()
  end

  defp build_artifact(world, commit, tree) do
    Ash.create(
      Artifact,
      %{
        owner_ref: world.actor.owner_ref,
        project_ref: world.project_id,
        source_environment_ref: world.source.id,
        commit_sha: commit,
        tree_sha: tree,
        migration_versions: migration_versions(world.source_workspace)
      },
      action: :build,
      actor: world.actor
    )
  end

  defp migration_versions(workspace) do
    workspace
    |> Schema.migrations()
    |> Enum.flat_map(fn file ->
      case MigrationClassifier.version_from_path(file) do
        {:ok, version} -> [version]
        :error -> []
      end
    end)
  end

  defp target_mechanism(world) do
    case Hosting.sandbox_for_environment(world.target.id) do
      {:ok, %{mechanism: stack}} when not is_nil(stack) -> Registry.fetch(stack)
      {:ok, _no_stack} -> Registry.fetch(world.target.target_stack)
      {:error, _absent} -> Registry.fetch(world.target.target_stack)
    end
  end

  defp pinned_artifact(%{target: %{current_artifact_ref: nil}}), do: {:ok, nil}

  defp pinned_artifact(world) do
    case Ash.get(Artifact, world.target.current_artifact_ref, actor: world.actor) do
      {:ok, artifact} -> {:ok, artifact}
      # A pin naming a row that is gone is not a reason to refuse a publish. It
      # is a first publish as far as everything downstream is concerned, and
      # the tier classifier is told so by the empty diff rather than by a nil
      # it would have to interpret.
      {:error, _absent} -> {:ok, nil}
    end
  end

  defp changes_since(_world, nil), do: {:ok, []}

  defp changes_since(world, previous) do
    case Repository.changed_since(world.source_workspace, previous.source_commit_sha, rev(world)) do
      {:ok, entries} ->
        {:ok, Enum.map(entries, &change(world, &1))}

      # ⚠️ Not a failure: an unreadable diff goes to the classifier as one
      # change with no source, which it rates a higher tier.
      {:error, reason} ->
        {:ok, [%TierClassifier.Change{path: inspect(reason), source: nil, status: :modified}]}
    end
  end

  defp change(_world, {:deleted, path}),
    do: %TierClassifier.Change{path: path, source: nil, status: :deleted}

  defp change(world, {status, path}) do
    source =
      case Repository.show(world.source_workspace, rev(world), path) do
        {:ok, contents} -> contents
        {:error, _unreadable} -> nil
      end

    %TierClassifier.Change{path: path, source: source, status: status}
  end

  defp rev(%{commit: commit}) when is_binary(commit), do: commit
  defp rev(_world), do: "HEAD"
end
