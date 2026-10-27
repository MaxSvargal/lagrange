defmodule Lagrange.Engine.Profiles.Files do
  @moduledoc """
  The agent configuration as files, and the resolver from the command line:
  what `mix lagrange.config.export`, `import` and `resolve` do and print, each returning
  `{:ok, lines}` or `{:error, line}`.

  The tree is `profiles/`, one YAML file per scope (`global.yaml`,
  `plan-free.yaml`, `tenant-<id>.yaml`, ...), each naming its scope and
  holding the current settings of every subject with a layer there:

      scope: tenant
      scope_key: 7b0e8c56-...
      subjects:
        coder:
          tier: reasoning

  Import publishes, as the named operator, each layer whose settings differ
  from its current version, through the same action as the admin, so the
  same validation and audit apply. A layer the files leave out is left as
  it is. Every publish of one import is one transaction: a refusal writes
  nothing and names the layer.
  """

  alias Lagrange.Engine
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Explain
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Subjects

  @dir "profiles"

  @doc "Writes every current layer under `dir/profiles/`, one file per scope."
  @spec export(Path.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def export(dir) do
    root = Path.join(dir, @dir)
    File.mkdir_p!(root)

    written =
      current()
      |> Enum.chunk_by(&{&1.scope_kind, &1.scope_key})
      |> Enum.map(fn [first | _] = layers ->
        path = Path.join(root, file_name(first.scope_kind, first.scope_key))

        document =
          %{"scope" => Atom.to_string(first.scope_kind), "subjects" => subjects(layers)}
          |> then(&if(first.scope_key, do: Map.put(&1, "scope_key", first.scope_key), else: &1))

        File.write!(path, Ymlr.document!(document))
        "config -- wrote #{Path.relative_to_cwd(path)} (#{length(layers)} subjects)"
      end)

    with {:ok, prompts} <- Lagrange.Engine.Prompt.Files.export(dir), do: {:ok, written ++ prompts}
  rescue
    error in File.Error -> {:error, "config -- #{Exception.message(error)}"}
  end

  @doc """
  Publishes, as the operator registered as `email`, each layer under
  `dir/profiles/` whose settings differ from its current version.
  """
  @spec import(Path.t(), String.t(), String.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def import(dir, email, note) do
    with {:ok, operator} <- operator(email),
         {:ok, wanted} <- read(dir),
         {:ok, prompts} <- Lagrange.Engine.Prompt.Files.import(dir, operator, note) do
      now = Map.new(current(), &{{&1.scope_kind, &1.scope_key, &1.subject}, &1.settings})
      changed = Enum.reject(wanted, fn {key, settings} -> Map.get(now, key) == settings end)

      with {:ok, lines} <- publish(changed, operator, note), do: {:ok, prompts ++ lines}
    end
  end

  @doc """
  `subject` resolved for a launch with the given `:plan`, `:tenant` and
  `:attempt`, as `field  value  source` lines.
  """
  @spec resolve(String.t(), keyword()) :: {:ok, [String.t()]} | {:error, String.t()}
  def resolve(subject, opts) do
    with :ok <- subject(subject),
         {:ok, plan} <- plan(opts[:plan]) do
      scope =
        %{plan: plan, tenant_id: opts[:tenant]}
        |> Map.reject(fn {_key, value} -> is_nil(value) end)

      context = %{Loader.context(scope, subject) | attempt: opts[:attempt] || 1}
      resolved = Profiles.resolve(subject, context)
      registry = if resolved.registry == :ok, do: [], else: ["registry unreadable: defaults"]

      warning =
        case Lagrange.Engine.Prompt.resolved_tier_warning(subject, resolved) do
          nil -> []
          warning -> ["warning: prompt #{warning}"]
        end

      {:ok, registry ++ Explain.lines(resolved) ++ warning}
    end
  end

  # Every current layer, sorted so that one scope's layers are one run.
  defp current do
    Engine.current_profile_layers!(
      authorize?: false,
      query: [sort: [scope_kind: :asc, scope_key: :asc, subject: :asc]]
    )
  end

  defp subjects(layers), do: Map.new(layers, &{&1.subject, &1.settings})

  defp file_name(:global, nil), do: "global.yaml"
  defp file_name(kind, key), do: "#{kind}-#{String.replace(key, ~r/[^\w.-]/u, "_")}.yaml"

  defp operator(email) do
    case Lagrange.Engine.Tenants.operator_by_email(email) do
      {:ok, %{configures_agents?: true} = operator} ->
        {:ok, operator}

      {:ok, _operator} ->
        {:error, "config -- #{email} may not configure agents; nothing was published"}

      {:error, _not_found} ->
        {:error, "config -- no operator is registered as #{email}"}
    end
  end

  # Every layer the files hold, keyed as the registry keys a current layer.
  defp read(dir) do
    dir
    |> Path.join(@dir)
    |> Path.join("*.yaml")
    |> Path.wildcard()
    |> Enum.reduce_while({:ok, %{}}, fn path, {:ok, acc} ->
      case layers(path) do
        {:ok, layers} -> {:cont, {:ok, Map.merge(acc, layers)}}
        {:error, why} -> {:halt, {:error, "config -- #{Path.relative_to_cwd(path)}: #{why}"}}
      end
    end)
  end

  defp layers(path) do
    with {:ok, document} <- yaml(path),
         %{"scope" => scope_name, "subjects" => %{} = subjects} <- document,
         scope when not is_nil(scope) <- Profiles.scope(scope_name) do
      key = document["scope_key"] && to_string(document["scope_key"])

      {:ok,
       Map.new(subjects, fn {subject, settings} -> {{scope, key, subject}, settings || %{}} end)}
    else
      {:error, why} -> {:error, why}
      _malformed -> {:error, "needs `scope` (a scope kind) and `subjects` (a map)"}
    end
  end

  defp yaml(path) do
    case YamlElixir.read_from_file(path) do
      {:ok, document} -> {:ok, document}
      {:error, error} -> {:error, "not YAML: #{Exception.message(error)}"}
    end
  end

  defp publish([], _operator, _note), do: {:ok, ["config -- nothing differs; nothing published"]}

  defp publish(changed, operator, note) do
    Ash.transact(Lagrange.Engine.Profiles.Layer, fn ->
      Enum.reduce_while(changed, {:ok, []}, fn {{scope, key, subject}, settings}, {:ok, lines} ->
        attrs = %{
          subject: subject,
          scope_kind: scope,
          scope_key: key,
          settings: settings,
          note: note
        }

        case Engine.publish_profile_layer(attrs, actor: operator) do
          {:ok, row} ->
            line = "config -- published #{subject} at #{where(scope, key)} as v#{row.version}"
            {:cont, {:ok, lines ++ [line]}}

          {:error, error} ->
            {:halt,
             {:error,
              "config -- #{subject} at #{where(scope, key)} was refused, nothing was " <>
                "published: #{Exception.message(error)}"}}
        end
      end)
    end)
    |> case do
      {:ok, {:ok, lines}} -> {:ok, lines}
      {:ok, lines} when is_list(lines) -> {:ok, lines}
      {:error, line} when is_binary(line) -> {:error, line}
      {:error, error} -> {:error, "config -- nothing was published: #{inspect(error)}"}
    end
  end

  defp where(:global, nil), do: "global"
  defp where(scope, key), do: "#{scope} #{key}"

  defp subject(subject) do
    if Subjects.valid?(subject), do: :ok, else: {:error, "config -- no agent subject #{subject}"}
  end

  defp plan(nil), do: {:ok, nil}

  defp plan(name) do
    case Lagrange.Engine.Meter.plan(name) do
      nil ->
        {:error,
         "config -- no plan #{name}; plans are #{Enum.join(Lagrange.Engine.Meter.plans(), ", ")}"}

      plan ->
        {:ok, plan}
    end
  end
end
