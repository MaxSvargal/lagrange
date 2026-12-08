defmodule Lagrange.Hosting.Wipe do
  @moduledoc """
  Removes every tenant's work on this host through the platform's own destroy
  paths (`hosting/FR-1960`): the product's projects and sites through its port
  (`hosting/FR-1961`), then every sandbox, workspace and store snapshot.
  Accounts, organizations, subscriptions, payments and invoices are not touched.
  Counts only, unless `yes: true`.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Beam.WorkspaceHome
  alias Lagrange.Hosting.Destroy
  alias Lagrange.Hosting.Product
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.StoreSnapshot
  alias Lagrange.Hosting.StoreSnapshots
  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Filesystem

  @type report :: %{
          kind: atom(),
          found: non_neg_integer(),
          removed: non_neg_integer(),
          failures: [{term(), term()}]
        }

  @type kind ::
          {atom(), (-> {:ok, [term()]} | {:error, term()}), (term() -> term()),
           (term() -> :ok | {:ok, term()} | {:error, term()})}

  @doc """
  One report per kind, the product's first. `opts`: `yes:` (false), `product:`
  (the registered `Lagrange.Hosting.Product`), `kinds:` (`kinds/0`).
  """
  @spec run(keyword()) :: [report()]
  def run(opts \\ []) do
    yes? = Keyword.get(opts, :yes, false)
    product = Keyword.get_lazy(opts, :product, &Product.impl/0)

    product_reports(product, yes?) ++
      Enum.map(Keyword.get_lazy(opts, :kinds, &kinds/0), fn {kind, list, id, remove} ->
        case attempt(list) do
          {:ok, items} -> sweep(kind, items, id, remove, yes?)
          {:error, reason} -> unlisted(kind, reason)
        end
      end)
  end

  @doc "The platform's kinds, in removal order: `{kind, list, id, remove}`."
  @spec kinds() :: [kind()]
  def kinds do
    [
      {:sandboxes, &sandboxes/0, & &1.id, &Destroy.destroy_sandbox/1},
      {:workspaces, &workspaces/0, & &1, &remove_workspace/1},
      {:store_snapshots, &snapshots/0, & &1.id, &StoreSnapshots.reap_snapshot/1}
    ]
  end

  @doc """
  The report of `items`: with `yes?` each is removed with `remove`, and a
  failure is logged with the item's `id` and kept in the report while the
  others go on.
  """
  @spec sweep(atom(), [term()], (term() -> term()), (term() -> term()), boolean()) :: report()
  def sweep(kind, items, id, remove, yes?) do
    report = %{kind: kind, found: length(items), removed: 0, failures: []}

    if yes? do
      items
      |> Enum.reduce(report, fn item, report ->
        case attempt(fn -> remove.(item) end) do
          {:ok, _} ->
            %{report | removed: report.removed + 1}

          {:error, reason} ->
            Logger.warning("wipe: #{kind} #{inspect(id.(item))} not removed: #{inspect(reason)}")
            %{report | failures: [{id.(item), reason} | report.failures]}
        end
      end)
      |> Map.update!(:failures, &Enum.reverse/1)
    else
      report
    end
  end

  @doc "Runs the wipe on this node and prints a line per kind and per failure."
  @spec main(keyword()) :: :ok
  def main(opts) do
    yes? = Keyword.get(opts, :yes, false)

    for report <- run(yes: yes?) do
      IO.puts(line(report, yes?))
      for {id, reason} <- report.failures, do: IO.puts("  #{inspect(id)}: #{inspect(reason)}")
    end

    unless yes?, do: IO.puts("dry run: nothing removed; pass --yes to remove")
    :ok
  end

  @doc false
  def line(%{kind: kind, found: found}, false), do: "#{kind}: #{found}"

  def line(%{kind: kind, found: found, removed: removed, failures: failures}, true),
    do: "#{kind}: #{removed} of #{found} removed, #{length(failures)} failed"

  defp product_reports(nil, _yes?), do: []

  defp product_reports(product, yes?) do
    Code.ensure_loaded(product)

    if function_exported?(product, :wipe_tenant_work, 1) do
      try do
        product.wipe_tenant_work(yes: yes?)
      rescue
        error -> [unlisted(:product, Exception.message(error))]
      end
    else
      []
    end
  end

  defp unlisted(kind, reason) do
    Logger.warning("wipe: #{kind} not listed: #{inspect(reason)}")
    %{kind: kind, found: 0, removed: 0, failures: [{:listing, reason}]}
  end

  defp attempt(fun) do
    case fun.() do
      :ok -> {:ok, nil}
      {:ok, value} -> {:ok, value}
      {:error, reason, path} -> {:error, {reason, path}}
      {:error, reason} -> {:error, reason}
      other -> {:error, {:unexpected, other}}
    end
  rescue
    error -> {:error, Exception.message(error)}
  catch
    :exit, reason -> {:error, {:exit, reason}}
  end

  defp sandboxes, do: Ash.read(SandboxRecord, authorize?: false)

  defp snapshots do
    StoreSnapshot
    |> Ash.Query.filter(state != :reaped)
    |> Ash.read(authorize?: false)
  end

  defp workspaces do
    with {:ok, homes} <- Ash.read(WorkspaceHome, authorize?: false) do
      {:ok, Enum.sort(Enum.uniq(local_workspaces() ++ Enum.map(homes, & &1.workspace)))}
    end
  end

  defp local_workspaces do
    case Filesystem.root() do
      root when is_binary(root) and root != "" ->
        for tenant <- ls(root),
            environment <- ls(Path.join([root, tenant, "workspaces"])),
            do: Path.join([tenant, "workspaces", environment])

      _unset ->
        []
    end
  end

  defp ls(path) do
    case Backend.ls(path) do
      {:ok, names} -> Enum.sort(names)
      {:error, _reason} -> []
    end
  end

  defp remove_workspace(key) do
    with :ok <- workspace_key(key),
         {:ok, root} <- storage_root(),
         {:ok, _} <- attempt(fn -> Backend.rm_rf(Path.join(root, key)) end) do
      forget_home(key)
    end
  end

  defp workspace_key(key) do
    case Path.split(key) do
      [tenant, "workspaces", environment]
      when tenant not in [".", "..", "/"] and environment not in [".", ".."] ->
        :ok

      _other ->
        {:error, {:not_a_workspace_key, key}}
    end
  end

  defp storage_root do
    case Filesystem.root() do
      root when is_binary(root) and root != "" -> {:ok, root}
      _unset -> {:error, :storage_root_not_configured}
    end
  end

  defp forget_home(key) do
    WorkspaceHome
    |> Ash.Query.for_read(:for_workspace, %{workspace: key}, authorize?: false)
    |> Ash.read_one()
    |> case do
      {:ok, nil} -> :ok
      {:ok, home} -> Ash.destroy(home, authorize?: false)
      {:error, reason} -> {:error, reason}
    end
  end
end
