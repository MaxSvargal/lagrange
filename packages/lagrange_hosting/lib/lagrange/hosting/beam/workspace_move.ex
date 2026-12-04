defmodule Lagrange.Hosting.Beam.WorkspaceMove do
  @moduledoc """
  Moves a stopped workspace to another gateway's disk and records the new home
  only once the copy is verified (`sandbox/FR-1561`, design D7). The copy goes
  through the workspace verbs of both homes; the old copy is set aside as
  `<root>.moved-<YYYY-MM-DD>` on its host until the operator prunes it.

  The gateways' links live on the serving node, so the operator reaches this
  module through `mix host.eval`: `mix lagrange.hosting.workspace.move` and
  `mix lagrange.hosting.workspace.prune --gateways` do that.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.WorkspaceHome
  alias Lagrange.Hosting.Beam.WorkspaceHomes
  alias Lagrange.Hosting.Beam.WorkspaceReclaim
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Storage.Backend.Gateway, as: Remote
  alias Lagrange.Storage.Backend.Local
  alias Lagrange.Storage.Workspace.Session

  @batch_bytes 8 * 1024 * 1024
  @parallel 4
  @active_states [:starting, :running, :stopping]

  @typedoc "Where a workspace lives on one gateway's disk: backend, its handle, and the root."
  @type endpoint :: {module(), term(), String.t()}

  @doc """
  Moves the workspace `key` (`<tenant>/workspaces/<environment>`) to the
  gateway `to_gateway_id`. Answers the new home, or why the move was refused or
  failed, with the old home and the old copy kept.

  `:endpoint` maps a gateway and a key to the workspace's `t:endpoint/0` on
  that gateway's disk; by default `endpoint/2`. `:reclaim` gives the source
  root's files that a sandbox uid owns back to the gateway account before the
  copy; by default `WorkspaceReclaim.reclaim/1`. A file still unreadable then
  fails the move, naming it.
  """
  @spec move(String.t(), String.t(), keyword()) :: {:ok, WorkspaceHome.t()} | {:error, term()}
  def move(key, to_gateway_id, opts \\ []) do
    endpoint = Keyword.get(opts, :endpoint, &endpoint/2)
    reclaim = Keyword.get(opts, :reclaim, &WorkspaceReclaim.reclaim/1)

    with {:ok, to} <- gateway(to_gateway_id),
         {:ok, home} <- home(key),
         :ok <- elsewhere(home, to),
         {:ok, from} <- gateway(home.gateway_id),
         {:ok, source} <- endpoint_of(endpoint, from, key),
         {:ok, target} <- endpoint_of(endpoint, to, key),
         {:ok, moving} <- begin(home) do
      result =
        safely(fn ->
          with :ok <- idle(key, source),
               :ok <- reclaim.(elem(source, 2)),
               do: copy(source, target)
        end)

      finish(moving, to, source, result)
    end
  end

  @doc """
  Moves every workspace homed on `from` to `to`, #{@parallel} at a time, and
  answers each workspace's result. A workspace in use is refused as `move/3`
  refuses it.
  """
  @spec move_all(Gateway.t(), Gateway.t(), keyword()) :: [{String.t(), term()}]
  def move_all(%Gateway{} = from, %Gateway{} = to, opts \\ []) do
    from
    |> workspaces()
    |> Task.async_stream(fn key -> {key, move(key, to.id, opts)} end,
      max_concurrency: @parallel,
      timeout: :infinity,
      ordered: false
    )
    |> Enum.map(fn {:ok, result} -> result end)
  end

  @doc "The workspace `key` on `gateway`'s disk: this host's for the platform gateway, else over its link."
  @spec endpoint(Gateway.t(), String.t()) :: endpoint() | nil
  def endpoint(gateway, key) do
    case Lagrange.Storage.Filesystem.root() do
      root when is_binary(root) and root != "" ->
        path = Path.join(Path.expand(root), key)

        case gateway do
          %Gateway{launch_target: nil} -> {Local, nil, path}
          %Gateway{id: id} -> {Remote, {WorkspaceHomes, id}, path}
        end

      _none ->
        nil
    end
  end

  @doc """
  Lists, and with `yes: true` removes, the moved copies older than `days`
  days on this host and on every remote gateway with a ready link
  (`sandbox/FR-1561`). Answers each host's copies or why it was not reached.
  """
  @spec prune(non_neg_integer(), keyword()) :: [
          {String.t(), {:ok, [String.t()]} | {:error, term()}}
        ]
  def prune(days, opts \\ []) do
    remove? = Keyword.get(opts, :yes, false)
    today = Keyword.get(opts, :today, Date.utc_today())

    local =
      case Lagrange.Storage.Filesystem.root() do
        root when is_binary(root) and root != "" ->
          Local.moved_copies(Path.expand(root), days, today, remove?)

        _none ->
          {:error, :no_storage_root}
      end

    remote =
      for id <- Links.ready_ids() do
        request = {:moved_copies, days, Date.to_iso8601(today), remove?}
        {id, Remote.call({WorkspaceHomes, id}, request)}
      end

    [{"local", local} | remote]
  end

  @doc false
  def main(argv) do
    {opts, args, _invalid} =
      OptionParser.parse(argv, strict: [to: :string, from: :string, idle_only: :boolean])

    result =
      with {:ok, to} <- named(opts[:to]) do
        case {args, opts[:from]} do
          {[key], nil} ->
            report(key, move(key, to.id), false)

          {[], from} when is_binary(from) ->
            with {:ok, from} <- named(from) do
              for {key, moved} <- move_all(from, to), do: report(key, moved, opts[:idle_only])
              :ok
            end

          _usage ->
            {:error, :usage}
        end
      end

    case result do
      {:error, reason} -> IO.puts("move: #{inspect(reason)}")
      _done -> :ok
    end
  end

  defp report(key, {:ok, home}, _idle_only), do: IO.puts("moved #{key} to #{home.gateway_id}")

  defp report(key, {:error, {:busy, reason}}, true),
    do: IO.puts("skipped #{key}: in use (#{reason})")

  defp report(key, {:error, reason}, _idle_only), do: IO.puts("failed #{key}: #{inspect(reason)}")

  defp named(nil), do: {:error, :no_gateway_named}

  defp named(name) do
    query =
      case Ash.Type.cast_input(Ash.Type.UUID, name, []) do
        {:ok, id} when is_binary(id) ->
          Ash.Query.filter(Gateway, id == ^id or node_name == ^name or launch_target == ^name)

        _ ->
          Ash.Query.filter(Gateway, node_name == ^name or launch_target == ^name)
      end

    query
    |> Ash.Query.limit(1)
    |> Ash.read_one!(actor: Actor.platform())
    |> case do
      nil -> {:error, {:no_gateway, name}}
      gateway -> {:ok, gateway}
    end
  end

  defp gateway(id) do
    case Ash.get(Gateway, id, actor: Actor.platform()) do
      {:ok, gateway} -> {:ok, gateway}
      {:error, _} -> {:error, {:no_gateway, id}}
    end
  end

  defp endpoint_of(endpoint, gateway, key) do
    case endpoint.(gateway, key) do
      {_mod, _at, root} = found when is_binary(root) -> {:ok, found}
      nil -> {:error, :no_storage_root}
    end
  end

  # A workspace without a home row lives on the platform host's gateway.
  defp home(key) do
    case WorkspaceHomes.home_row(key) do
      %WorkspaceHome{} = home -> {:ok, home}
      nil -> claim_local(key)
    end
  end

  defp claim_local(key) do
    with %Gateway{} = local <- local_gateway(),
         {:ok, home} <-
           Ash.create(WorkspaceHome, %{workspace: key, gateway_id: local.id},
             action: :claim,
             actor: Actor.platform()
           ) do
      {:ok, home}
    else
      nil ->
        {:error, :no_platform_gateway}

      {:error, _claimed_meanwhile} ->
        case WorkspaceHomes.home_row(key) do
          nil -> {:error, :no_home}
          home -> {:ok, home}
        end
    end
  end

  defp local_gateway do
    Gateway
    |> Ash.Query.filter(is_nil(launch_target))
    |> Ash.Query.limit(1)
    |> Ash.read_one(actor: Actor.platform())
    |> case do
      {:ok, gateway} -> gateway
      {:error, _} -> nil
    end
  end

  defp elsewhere(%WorkspaceHome{gateway_id: id}, %Gateway{id: id}), do: {:error, :already_home}
  defp elsewhere(_home, _to), do: :ok

  # `:moving` first: from here on placement keeps every start of the workspace
  # waiting, so the check for a running sandbox below cannot be overtaken.
  defp begin(home) do
    case Ash.update(home, %{}, action: :begin_move, actor: Actor.platform()) do
      {:ok, moving} -> {:ok, moving}
      {:error, _} -> {:error, :already_moving}
    end
  end

  defp idle(key, {_mod, _at, root}) do
    [tenant, "workspaces", environment] = Path.split(key)

    records =
      SandboxRecord
      |> Ash.Query.filter(owner_ref == ^tenant and environment_ref == ^environment)
      |> Ash.read!(actor: Actor.for_tenant_id(tenant))

    cond do
      Enum.any?(records, &(&1.state in @active_states)) -> {:error, {:busy, :sandbox_running}}
      placed?(Enum.map(records, & &1.id)) -> {:error, {:busy, :sandbox_placed}}
      Session.whereis(root) -> {:error, {:busy, :agent_turn}}
      true -> :ok
    end
  end

  defp placed?([]), do: false

  defp placed?(ids) do
    Placement
    |> Ash.Query.filter(sandbox_id in ^ids and active == true)
    |> Ash.exists?(actor: Actor.platform())
  end

  defp finish(moving, to, {mod, at, root}, :ok) do
    moved =
      Ash.update!(moving, %{to_gateway_id: to.id}, action: :finish_move, actor: Actor.platform())

    case mod.call(at, {:set_aside, root, Date.to_iso8601(Date.utc_today())}) do
      {:ok, _aside} ->
        :ok

      refused ->
        Logger.warning(
          "workspace move: #{moving.workspace} moved, its old copy #{root} was not " <>
            "set aside: #{inspect(refused)}"
        )
    end

    {:ok, moved}
  end

  defp finish(moving, _to, _source, failed) do
    Ash.update!(moving, %{}, action: :abort_move, actor: Actor.platform())
    {:error, reason(failed)}
  end

  defp reason({:error, reason}), do: reason
  defp reason({:error, reason, path}), do: {reason, path}
  defp reason(other), do: other

  # Whatever goes wrong after `:moving` ends the move, so no workspace is
  # left waiting.
  defp safely(fun) do
    fun.()
  rescue
    error -> {:error, {:copy_failed, Exception.message(error)}}
  catch
    :exit, reason -> {:error, {:copy_failed, reason}}
  end

  defp copy({smod, sat, sroot} = source, {tmod, tat, troot} = target) do
    with :ok <- distinct(source, target),
         {:ok, before} <- smod.call(sat, {:manifest, sroot}),
         {:ok, entries} <- smod.call(sat, {:tree, sroot, "", [targets: true]}),
         {:ok, _cleared} <- tmod.call(tat, {:rm_rf, troot, ""}),
         :ok <- tmod.call(tat, {:mkdir_p, troot, ""}),
         :ok <- transfer(source, target, entries),
         {:ok, copied} <- tmod.call(tat, {:manifest, troot}),
         {:ok, now} <- smod.call(sat, {:manifest, sroot}),
         :ok <- same(:copy, before, copied),
         :ok <- same(:source_changed, before, now) do
      same(:history, history(source), history(target))
    end
  end

  # Both roots are one absolute path; a gateway that still mounts the
  # platform host's tenants export sees the source itself, and clearing the
  # target would delete it.
  defp distinct({smod, sat, sroot}, {tmod, tat, troot}) do
    marker = ".lagrange-move-#{System.unique_integer([:positive])}"

    with :ok <- smod.call(sat, {:write, sroot, marker, "", nil}) do
      seen = tmod.call(tat, {:lstat, troot, marker})
      _ = smod.call(sat, {:rm, sroot, marker})
      if match?({:ok, _}, seen), do: {:error, :same_disk}, else: :ok
    end
  end

  # Directories first so empty ones exist, then files in batches, symlinks,
  # and last each directory's mode and time, deepest first, so a read-only
  # directory is closed only once its contents are in.
  defp transfer({_smod, _sat, _sroot} = source, {tmod, tat, troot}, entries) do
    dirs = Enum.filter(entries, &(&1.type == :directory))
    files = Enum.filter(entries, &(&1.type == :regular))
    links = Enum.filter(entries, &(&1.type == :symlink))

    with :ok <- tmod.call(tat, {:write_many, troot, Enum.map(dirs, &{&1.path, :directory, nil})}),
         :ok <- copy_files(source, {tmod, tat, troot}, files),
         :ok <-
           tmod.call(
             tat,
             {:write_many, troot, Enum.map(links, &{&1.path, {:symlink, &1.target}, nil})}
           ) do
      closing = for dir <- Enum.reverse(dirs), do: {dir.path, :directory, dir.mode, dir.mtime}
      tmod.call(tat, {:write_many, troot, closing})
    end
  end

  defp copy_files(source, target, files) do
    files
    |> batches()
    |> Enum.reduce_while(:ok, fn batch, :ok ->
      case copy_batch(source, target, batch) do
        :ok -> {:cont, :ok}
        failed -> {:halt, failed}
      end
    end)
  end

  defp batches(files) do
    Enum.chunk_while(
      files,
      {[], 0},
      fn file, {acc, size} ->
        if acc != [] and size + file.size > @batch_bytes,
          do: {:cont, Enum.reverse(acc), {[file], file.size}},
          else: {:cont, {[file | acc], size + file.size}}
      end,
      fn
        {[], _size} -> {:cont, {[], 0}}
        {acc, _size} -> {:cont, Enum.reverse(acc), {[], 0}}
      end
    )
  end

  defp copy_batch({smod, sat, sroot}, {tmod, tat, troot}, batch) do
    with %{} = read <- smod.call(sat, {:read_many, sroot, Enum.map(batch, & &1.path)}),
         {:ok, writes} <- writes(batch, read) do
      tmod.call(tat, {:write_many, troot, writes})
    end
  end

  defp writes(batch, read) do
    Enum.reduce_while(batch, {:ok, []}, fn file, {:ok, acc} ->
      case Map.fetch!(read, file.path) do
        {:ok, bytes} -> {:cont, {:ok, [{file.path, bytes, file.mode, file.mtime} | acc]}}
        {:error, reason} -> {:halt, {:error, {:unreadable, file.path, reason}}}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      failed -> failed
    end
  end

  defp history({mod, at, root}) do
    {head, head_status} = mod.call(at, {:git, root, "", ["rev-parse", "HEAD"], []})
    {_output, fsck_status} = mod.call(at, {:git, root, "", ["fsck", "--connectivity-only"], []})
    {String.trim(head), head_status, fsck_status}
  end

  defp same(_what, same, same), do: :ok

  defp same(what, expected, found) when is_list(expected) and is_list(found) do
    expected = MapSet.new(expected)
    found = MapSet.new(found)
    missing = expected |> MapSet.difference(found) |> Enum.take(5)
    extra = found |> MapSet.difference(expected) |> Enum.take(5)
    {:error, {:manifest_differs, what, missing: missing, extra: extra}}
  end

  defp same(what, expected, found), do: {:error, {:differs, what, expected, found}}

  defp workspaces(%Gateway{id: id} = gateway) do
    homed =
      WorkspaceHome
      |> Ash.Query.filter(gateway_id == ^id and state == :home)
      |> Ash.read!(actor: Actor.platform())
      |> Enum.map(& &1.workspace)

    Enum.uniq(homed ++ unhomed(gateway))
  end

  # Workspaces on the platform host's disk that no row names yet.
  defp unhomed(%Gateway{launch_target: nil}) do
    case Lagrange.Storage.Filesystem.root() do
      root when is_binary(root) and root != "" ->
        root = Path.expand(root)

        root
        |> Path.join("*/workspaces/*")
        |> Path.wildcard()
        |> Enum.reject(&String.contains?(Path.basename(&1), ".moved-"))
        |> Enum.filter(&File.dir?/1)
        |> Enum.map(&Path.relative_to(&1, root))
        |> Enum.reject(&WorkspaceHomes.home_row/1)

      _none ->
        []
    end
  end

  defp unhomed(_remote), do: []
end
