defmodule Lagrange.Engine.Workspace.Fake do
  @moduledoc """
  `Lagrange.Engine.Workspace` without a platform, for tests and a
  credential-less dev (`engine/FR-442`): working trees are plain git
  repositories under the system temp directory, projects and environments
  live in a public ETS table, and no sandbox ever runs.
  """
  @behaviour Lagrange.Engine.Workspace

  @table __MODULE__
  @author %{name: "Lagrange", email: "platform@lagrange.invalid"}

  @impl true
  def workspace_for(tenant_id, environment_id) do
    path = root(tenant_id, environment_id)
    if File.dir?(path), do: {:ok, path}, else: {:error, :workspace_missing}
  end

  @impl true
  def ensure_workspace_for(tenant_id, environment_id) do
    path = root(tenant_id, environment_id)
    File.mkdir_p!(path)

    unless File.dir?(Path.join(path, ".git")),
      do: {_, 0} = System.cmd("git", ["init", "--quiet", path])

    {:ok, path}
  end

  @impl true
  def run_path(%{tenant_ref: tenant_ref, run_ref: run_ref}) do
    path = Path.join([base(), "runs", to_string(tenant_ref), to_string(run_ref)])
    File.mkdir_p!(path)
    {:ok, path}
  end

  @impl true
  def workspace_path(%{environment_ref: :none}), do: {:ok, nil}
  def workspace_path(%{environment_ref: nil}), do: {:error, :environment_missing}

  def workspace_path(%{tenant_ref: tenant_ref, environment_ref: environment_ref}),
    do: workspace_for(tenant_ref, environment_ref)

  @impl true
  def git(root, args, env) do
    case System.cmd("git", ["-C", root | args], env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim_trailing(out)}
      {out, status} -> {:error, {status, out}}
    end
  end

  @impl true
  def pinned(root), do: [{"GIT_DIR", Path.join(root, ".git")}]

  @impl true
  def status(root) do
    with {:ok, out} <- git(root, ["status", "--porcelain"], []),
         do: {:ok, String.split(out, "\n", trim: true)}
  end

  @impl true
  def head(root), do: git(root, ["rev-parse", "HEAD"], [])

  @impl true
  def changed_since(root, from, to) do
    with {:ok, out} <- git(root, ["diff", "--name-status", from, to], []) do
      entries =
        for line <- String.split(out, "\n", trim: true),
            [status, path] <- [String.split(line, "\t", parts: 2)],
            do: {change(status), path}

      {:ok, entries}
    end
  end

  @impl true
  def person_paths(_root), do: {:ok, []}

  @impl true
  def person_ranges(_root, _path), do: {:ok, []}

  @impl true
  def platform_author, do: @author

  @impl true
  def read(path), do: File.read(path)

  @impl true
  def write(path, bytes, opts) do
    with :ok <- File.write(path, bytes) do
      case opts[:mode] do
        nil -> :ok
        mode -> File.chmod(path, mode)
      end
    end
  end

  @impl true
  def append(path, bytes), do: File.write(path, bytes, [:append])

  @impl true
  def ls(path), do: File.ls(path)

  @impl true
  def mkdir_p(path), do: File.mkdir_p(path)

  @impl true
  def exists?(path), do: File.exists?(path)

  @impl true
  def rm(path), do: File.rm(path)

  @impl true
  def rm_rf(path), do: File.rm_rf(path)

  @impl true
  def run(path, [command | args], opts) do
    cd = Path.join(path, Keyword.get(opts, :cd, ""))
    env = Keyword.get(opts, :env, [])

    {output, status} = System.cmd(command, args, cd: cd, env: env, stderr_to_stdout: true)

    case opts[:on_output] do
      nil ->
        {:ok, %{status: status, output: output}}

      fun ->
        fun.(output)
        {:ok, %{status: status, output: ""}}
    end
  end

  @impl true
  def fetch_commit(root, from, sha) do
    with {:ok, _} <- git(root, ["fetch", "--quiet", from, sha], []), do: {:ok, sha}
  end

  @impl true
  def publish_ref(root, ref, sha) do
    with {:ok, _} <- git(root, ["update-ref", ref, sha], []), do: {:ok, sha}
  end

  @impl true
  def checkpoint(root, author) do
    git(root, ["add", "-A"], [])
    git(root, ["commit", "--quiet", "--allow-empty", "-m", "checkpoint"], identity(author))
  end

  @impl true
  def keep(root, ref, _sha, _subject, _author) do
    with {:ok, head} <- head(root), {:ok, _} <- publish_ref(root, ref, head), do: {:ok, head}
  end

  @impl true
  def restore(root, sha, subject, author) do
    with {:ok, _} <- git(root, ["read-tree", "--reset", "-u", sha], []),
         {:ok, _} <-
           git(root, ["commit", "--quiet", "--allow-empty", "-m", subject], identity(author)),
         {:ok, commit} <- head(root),
         do: {:ok, %{commit: commit, reverted: []}}
  end

  @impl true
  def project(id) do
    case :ets.lookup(table(), {:project, id}) do
      [{_, project}] -> {:ok, project}
      [] -> {:error, :not_found}
    end
  end

  @impl true
  def create_project(tenant_id, name, _opts) do
    project = %{id: Ecto.UUID.generate(), owner_ref: tenant_id, name: name}
    :ets.insert(table(), {{:project, project.id}, project})
    {:ok, project}
  end

  @impl true
  def create_environment(attrs, _opts) do
    environment = Map.put(attrs, :id, Ecto.UUID.generate())
    :ets.insert(table(), {{:environment, environment.id}, environment})
    {:ok, environment}
  end

  @impl true
  def list_environments(opts) do
    filter = get_in(opts, [:query, :filter]) || []

    environments =
      for {{:environment, _id}, environment} <- :ets.tab2list(table()),
          Enum.all?(filter, fn {key, value} -> Map.get(environment, key) == value end),
          do: environment

    {:ok, environments}
  end

  @impl true
  def list_installations(_project_id, _opts), do: {:ok, []}

  @impl true
  def decide_host(_host, _port), do: :ask

  @impl true
  def grant_network(attrs, _opts), do: {:ok, attrs}

  @impl true
  def record_host_request(attrs, _opts) do
    :ets.insert(table(), {{:host_request, attrs[:project_ref], make_ref()}, attrs})
    {:ok, attrs}
  end

  @impl true
  def open_host_requests(project_id, _opts),
    do:
      {:ok,
       for({{:host_request, ^project_id, _}, request} <- :ets.tab2list(table()), do: request)}

  @impl true
  def execute_in_sandbox(_record, _command, _opts), do: {:error, :no_sandbox}

  @impl true
  def destroy_sandbox(_ref), do: :ok

  @impl true
  def reserve_holder(holder, attrs, _opts),
    do:
      {:ok,
       hold(holder, Map.merge(%{holder_ref: holder, attached_at: nil, detached_at: nil}, attrs))}

  @impl true
  def attach_holder(holder, attrs, _opts) do
    held = held(holder) || %{holder_ref: holder}
    {:ok, hold(holder, Map.merge(held, Map.put(attrs, :attached_at, DateTime.utc_now())))}
  end

  @impl true
  def record_holder_sandbox(holder, attrs, _opts), do: {:ok, merge_held(holder, attrs)}

  @impl true
  def record_holder_start(holder, attrs, _opts), do: {:ok, merge_held(holder, attrs)}

  @impl true
  def record_holder_restore(holder, restore, _opts),
    do: {:ok, merge_held(holder, %{restore: restore})}

  @impl true
  def detach_holder(holder, _opts) do
    case held(holder) do
      nil -> {:ok, nil}
      attachment -> {:ok, hold(holder, Map.put(attachment, :detached_at, DateTime.utc_now()))}
    end
  end

  @impl true
  def holder_attachment(holder, _opts), do: {:ok, held(holder)}

  @impl true
  def backfill_holders(rows, _opts), do: {:ok, length(rows)}

  @impl true
  def restore_holder(_holder, _opts), do: nil

  @impl true
  def live_sandboxes, do: []

  @impl true
  def registries, do: []

  @impl true
  def restart_preview(_environment_id), do: {:error, :no_sandbox}

  @impl true
  def migration_version(path) do
    case Regex.run(~r/(\d{14})_[^\/]*\.exs$/, path) do
      [_, version] -> {:ok, version}
      nil -> {:error, :not_a_migration}
    end
  end

  defp change("A" <> _), do: :added
  defp change("D" <> _), do: :deleted
  defp change(_modified), do: :modified

  defp identity(%{name: name, email: email}),
    do: [
      {"GIT_AUTHOR_NAME", name},
      {"GIT_AUTHOR_EMAIL", email},
      {"GIT_COMMITTER_NAME", name},
      {"GIT_COMMITTER_EMAIL", email}
    ]

  defp identity(_other), do: identity(@author)

  defp root(tenant_id, environment_id),
    do: Path.join([base(), "workspaces", to_string(tenant_id), to_string(environment_id)])

  defp base, do: Path.join(System.tmp_dir!(), "lagrange-engine-workspace-fake")

  defp hold(holder, attachment) do
    :ets.delete(table(), {:holder, holder})
    :ets.insert(table(), {{:holder, holder}, attachment})
    attachment
  end

  defp merge_held(holder, attrs),
    do: hold(holder, Map.merge(held(holder) || %{holder_ref: holder}, attrs))

  defp held(holder) do
    case :ets.lookup(table(), {:holder, holder}) do
      [{_key, attachment} | _] -> attachment
      [] -> nil
    end
  end

  defp table do
    case :ets.whereis(@table) do
      :undefined ->
        try do
          :ets.new(@table, [:named_table, :public, :bag, {:heir, Process.whereis(:init), nil}])
        rescue
          ArgumentError -> @table
        end

      _tid ->
        @table
    end
  end
end
