defmodule Lagrange.Hosting.Declaration do
  @moduledoc """
  An application's `lagrange.yaml`: the secrets, settings, hosts, next steps and
  webhooks it needs (`sandbox/FR-241`). A secret's `pattern:` is the shape of
  its value that the composer holds back.

  `parse/1` never fails. A file that does not parse, and every malformed
  entry, becomes a finding naming its line; the well-formed entries are
  returned beside them. `reconcile/3` makes the project match the file.
  """
  @moduledoc tier: :public
  require Logger

  alias Lagrange.Hosting
  alias Lagrange.Hosting.KnownHosts

  @type finding :: %{line: pos_integer(), message: String.t()}
  @type entries :: %{
          secrets: [map()],
          settings: [map()],
          hosts: [map()],
          next_steps: [map()],
          webhooks: [map()]
        }

  @file_name "lagrange.yaml"
  @old_file_name "axonn.yaml"
  @name ~r/^[A-Z_][A-Z0-9_]*$/
  @sections [
    secrets: "name",
    settings: "name",
    hosts: "host",
    next_steps: "id",
    webhooks: "path"
  ]

  @doc "The file's entries and its malformed-entry findings."
  @spec parse(String.t()) :: {entries(), [finding()]}
  def parse(yaml) when is_binary(yaml) do
    case document(yaml) do
      {:ok, nil} -> {empty(), []}
      {:ok, {:map, _line, pairs}} -> sections(pairs)
      {:ok, node} -> {empty(), [finding(line(node), "the file must be a map of sections")]}
      {:error, finding} -> {empty(), [finding]}
    end
  end

  @doc """
  Declares the file's secrets and settings on `project`, grants every host
  `Lagrange.Hosting.KnownHosts.decide/2` does not refuse as a `:build` grant
  (`sandbox/FR-246`), and revokes every `:build` grant the file does not name
  or no longer passes.

  Values a person set are never touched, and grants from any other source
  are never revoked. A host a malformed entry still names keeps its grant,
  and a file that does not parse changes nothing.  Always `{:ok, report}`.
  """
  @spec reconcile(%{id: String.t()}, String.t(), keyword()) ::
          {:ok, %{findings: [finding()], next_steps: [map()]}}
  def reconcile(%{id: project_ref}, yaml, opts \\ []) do
    {entries, findings} = parse(yaml)
    granted_by = Keyword.get(opts, :granted_by, @file_name)

    applied =
      if unparsed?(findings) do
        []
      else
        Enum.flat_map(entries.secrets, &declare_secret(project_ref, &1)) ++
          Enum.flat_map(entries.settings, &declare_setting(project_ref, &1)) ++
          sync_hosts(project_ref, entries.hosts, kept_hosts(yaml, entries.hosts), granted_by)
      end

    {:ok,
     %{findings: Enum.sort_by(findings ++ applied, & &1.line), next_steps: entries.next_steps}}
  end

  @doc "The declaration's file name, at the application root."
  @spec file_name() :: String.t()
  def file_name, do: @file_name

  @doc """
  Reconciles `project` with the `lagrange.yaml` in `workspace`, with each entry only the file under its
  old name declares. A workspace with no file changes nothing: the project keeps what it had.
  """
  @spec reconcile_workspace(%{id: String.t()}, String.t(), keyword()) ::
          {:ok, %{findings: [finding()], next_steps: [map()]}}
  def reconcile_workspace(project, workspace, opts \\ []) do
    case {Lagrange.Storage.Backend.read(Path.join(workspace, @file_name)),
          Lagrange.Storage.Backend.read(Path.join(workspace, @old_file_name))} do
      {{:ok, yaml}, {:ok, old}} -> reconcile(project, merge(yaml, old), opts)
      {{:ok, yaml}, _absent} -> reconcile(project, yaml, opts)
      {_absent, {:ok, old}} -> reconcile(project, old, opts)
      _neither -> {:ok, %{findings: [], next_steps: []}}
    end
  end

  @doc "The file's text for `entries`, in the order `parse/1` reads."
  @spec render(map()) :: String.t()
  def render(entries) do
    Enum.map_join(@sections, fn {section, _key} ->
      case Map.get(entries, section, []) do
        [] -> ""
        items -> "#{section}:\n" <> Enum.map_join(items, &render_entry(section, &1))
      end
    end)
  end

  @doc """
  `yaml` with each entry of `addition` it does not already declare. Returns
  `yaml` unchanged when it lacks none, and when it has a malformed entry,
  which a rewrite would drop.
  """
  @spec merge(String.t(), String.t()) :: String.t()
  def merge(yaml, addition) do
    {mine, findings} = parse(yaml)
    {theirs, _findings} = parse(addition)

    missing =
      Map.new(@sections, fn {section, _key} ->
        have = MapSet.new(mine[section], &identity(section, &1))
        {section, Enum.reject(theirs[section], &MapSet.member?(have, identity(section, &1)))}
      end)

    if findings != [] or Enum.all?(missing, &match?({_section, []}, &1)),
      do: yaml,
      else: render(Map.new(@sections, fn {s, _key} -> {s, mine[s] ++ missing[s]} end))
  end

  @doc """
  `yaml` without the entries `removal` declares, except those one of `kept`
  also declares. Returns `yaml` unchanged when it has a malformed entry,
  which a rewrite would drop.
  """
  @spec drop(String.t(), String.t(), [String.t()]) :: String.t()
  def drop(yaml, removal, kept \\ []) do
    {mine, findings} = parse(yaml)
    {theirs, _findings} = parse(removal)
    others = Enum.map(kept, &elem(parse(&1), 0))

    remaining =
      Map.new(@sections, fn {section, _key} ->
        keep = MapSet.new(for e <- others, entry <- e[section], do: identity(section, entry))

        gone =
          MapSet.new(theirs[section], &identity(section, &1)) |> MapSet.difference(keep)

        {section, Enum.reject(mine[section], &MapSet.member?(gone, identity(section, &1)))}
      end)

    cond do
      findings != [] -> yaml
      remaining == Map.take(mine, Keyword.keys(@sections)) -> yaml
      true -> render(remaining)
    end
  end

  @fields [
    secrets: [:name, :needed_for, :works_without, :default, :pattern],
    settings: [:name, :default, :describes],
    hosts: [:host, :port],
    next_steps: [:id, :say],
    webhooks: [:path, :secret]
  ]

  defp render_entry(section, entry) do
    @fields[section]
    |> Enum.map(&{&1, Map.get(entry, &1)})
    |> Enum.reject(fn {_field, value} -> value in [nil, false] end)
    |> Enum.with_index()
    |> Enum.map_join(fn {{field, value}, index} ->
      "#{if index == 0, do: "  - ", else: "    "}#{field}: #{scalar(value)}\n"
    end)
  end

  defp scalar(value) when is_integer(value) or is_boolean(value), do: to_string(value)
  defp scalar(value), do: Jason.encode!(to_string(value))

  defp unparsed?([%{message: "the file does not parse" <> _} | _rest]), do: true
  defp unparsed?([%{message: "the file must be a map of sections"} | _rest]), do: true
  defp unparsed?(_findings), do: false

  defp declare_secret(project_ref, entry) do
    params = %{needed_for: entry.needed_for, default: entry.default}

    project_ref
    |> Hosting.declare_application_secret(entry.name, params, authorize?: false)
    |> refused(entry.line, "secret #{entry.name}")
  end

  defp declare_setting(project_ref, entry) do
    project_ref
    |> Hosting.declare_application_setting(entry.name, %{default: entry.default},
      authorize?: false
    )
    |> refused(entry.line, "setting #{entry.name}")
  end

  defp sync_hosts(project_ref, hosts, kept, granted_by) do
    decided = Enum.map(hosts, &{&1, KnownHosts.decide(&1.host, &1.port)})

    wanted =
      MapSet.new(
        for {entry, decision} <- decided, decision in [:grant, :ask], do: {entry.host, entry.port}
      )

    applied =
      Enum.flat_map(decided, fn {entry, decision} ->
        settle_host(project_ref, entry, decision, granted_by)
      end)

    applied ++ revoke_dropped(project_ref, wanted, kept)
  end

  defp settle_host(project_ref, entry, decision, granted_by) when decision in [:grant, :ask] do
    %{
      project_ref: project_ref,
      kind: :host,
      host: entry.host,
      port: entry.port,
      source: :build,
      granted_by: granted_by
    }
    |> Hosting.grant_network(authorize?: false)
    |> refused(entry.line, "host #{entry.host}")
  end

  defp settle_host(_project_ref, entry, {:refuse, why}, _granted_by),
    do: [finding(entry.line, "host #{entry.host} is never granted: #{why}")]

  defp revoke_dropped(project_ref, wanted, kept) do
    case Hosting.list_network_grants(project_ref,
           authorize?: false,
           query: [filter: [source: :build]]
         ) do
      {:ok, grants} ->
        for grant <- grants,
            not MapSet.member?(wanted, {grant.host, grant.port}),
            not MapSet.member?(kept, grant.host) do
          revoke(grant, project_ref)
        end

        []

      {:error, reason} ->
        Logger.warning("build grants of project #{project_ref} not read: #{inspect(reason)}")
        []
    end
  end

  defp revoke(grant, project_ref) do
    with {:error, reason} <- Hosting.revoke_network_grant(grant, authorize?: false) do
      Logger.warning(
        "build grant #{grant.host} of project #{project_ref} not revoked: #{inspect(reason)}"
      )
    end
  end

  # Hosts a malformed entry names: their grants stay until the entry is fixed.
  defp kept_hosts(yaml, hosts) do
    ~r/^\s*-?\s*host:\s*["']?([^\s"'#]+)/m
    |> Regex.scan(yaml, capture: :all_but_first)
    |> MapSet.new(&hd/1)
    |> MapSet.difference(MapSet.new(hosts, & &1.host))
  end

  defp refused({:ok, _row}, _line, _subject), do: []

  defp refused({:error, error}, line, subject) do
    [finding(line, "#{subject} was not applied: #{reason(error)}")]
  end

  defp reason(%{errors: [_ | _] = errors}), do: Enum.map_join(errors, "; ", &reason/1)
  defp reason(%{message: message}) when is_binary(message), do: message
  defp reason(error) when is_exception(error), do: Exception.message(error)
  defp reason(error), do: inspect(error)

  defp empty, do: %{secrets: [], settings: [], hosts: [], next_steps: [], webhooks: []}

  defp document(yaml) do
    case :yamerl_constr.string(String.to_charlist(yaml), [:detailed_constr]) do
      [] -> {:ok, nil}
      [{:yamerl_doc, root} | _rest] -> {:ok, simplify(root)}
    end
  catch
    {:yamerl_exception, [error | _rest]} -> {:error, parse_error(error)}
  end

  defp parse_error({:yamerl_parsing_error, _level, text, line, _column, _name, _token, _extra}),
    do: finding(line || 1, "the file does not parse: #{text}")

  defp parse_error(_other), do: finding(1, "the file does not parse")

  defp simplify({:yamerl_map, _, _, pres, pairs}),
    do: {:map, pres[:line], Enum.map(pairs, fn {k, v} -> {simplify(k), simplify(v)} end)}

  defp simplify({:yamerl_seq, _, _, pres, items, _count}),
    do: {:seq, pres[:line], Enum.map(items, &simplify/1)}

  defp simplify({:yamerl_null, _, _, pres}), do: {:scalar, pres[:line], nil}
  defp simplify({:yamerl_str, _, _, pres, text}), do: {:scalar, pres[:line], to_string(text)}

  defp simplify({_type, _, _, pres, value}) when is_list(value),
    do: {:scalar, pres[:line], to_string(value)}

  defp simplify({_type, _, _, pres, value}), do: {:scalar, pres[:line], value}

  defp line({_kind, line, _value}), do: line

  defp sections(pairs) do
    Enum.reduce(@sections, {empty(), []}, fn {section, key}, {entries, findings} ->
      case section_node(pairs, section) do
        nil ->
          {entries, findings}

        {:scalar, _line, nil} ->
          {entries, findings}

        {:seq, _line, items} ->
          {kept, found} = section_entries(section, key, items)
          {Map.put(entries, section, kept), findings ++ found}

        node ->
          {entries, findings ++ [finding(line(node), "#{section} must be a list")]}
      end
    end)
  end

  defp section_node(pairs, section) do
    name = Atom.to_string(section)

    Enum.find_value(pairs, fn
      {{:scalar, _line, ^name}, value} -> value
      _other -> nil
    end)
  end

  defp section_entries(section, key, items) do
    {kept, findings, _seen} =
      Enum.reduce(items, {[], [], MapSet.new()}, fn item, {kept, findings, seen} ->
        with {:ok, entry} <- entry(section, item),
             :ok <- unique(entry, section, key, seen) do
          {[entry | kept], findings, MapSet.put(seen, identity(section, entry))}
        else
          {:error, finding} -> {kept, [finding | findings], seen}
        end
      end)

    {Enum.reverse(kept), Enum.reverse(findings)}
  end

  defp unique(entry, section, key, seen) do
    if MapSet.member?(seen, identity(section, entry)),
      do: {:error, finding(entry.line, "#{label(entry, key)} is declared twice")},
      else: :ok
  end

  defp identity(:hosts, entry), do: {entry.host, entry.port}
  defp identity(:next_steps, entry), do: entry.id
  defp identity(:webhooks, entry), do: entry.path
  defp identity(_section, entry), do: entry.name

  defp label(%{host: host}, "host"), do: host
  defp label(%{path: path}, "path"), do: path
  defp label(entry, _key), do: Map.get(entry, :name) || Map.get(entry, :id)

  defp entry(section, {:map, line, pairs}) do
    fields =
      Map.new(pairs, fn {{:scalar, _, key}, {_kind, _line, value}} -> {to_string(key), value} end)

    shaped(section, line, fields)
  rescue
    FunctionClauseError ->
      {:error, finding(line, "an entry of #{section} has a key that is not text")}
  end

  defp entry(section, node),
    do: {:error, finding(line(node), "each entry of #{section} must be a map")}

  defp shaped(:secrets, line, fields) do
    with {:ok, name} <- name(fields, line, "secret"),
         {:ok, pattern} <- pattern(fields["pattern"], line, name) do
      {:ok,
       %{
         line: line,
         name: name,
         needed_for: text(fields["needed_for"]),
         default: text(fields["default"]),
         works_without: fields["works_without"] == true,
         pattern: pattern
       }}
    end
  end

  defp shaped(:settings, line, fields) do
    with {:ok, name} <- name(fields, line, "setting") do
      {:ok,
       %{
         line: line,
         name: name,
         default: text(fields["default"]),
         describes: text(fields["describes"])
       }}
    end
  end

  defp shaped(:hosts, line, fields) do
    case {text(fields["host"]), fields["port"]} do
      {nil, _port} ->
        {:error, finding(line, "a host entry names no host")}

      {host, port} when is_integer(port) and port in 1..65_535 ->
        {:ok, %{line: line, host: host, port: port}}

      {host, nil} ->
        {:error, finding(line, "host #{host} names no port; add `port: 443` or the port it uses")}

      {host, port} ->
        {:error,
         finding(line, "host #{host} has port #{inspect(port)}, not a number from 1 to 65535")}
    end
  end

  defp shaped(:next_steps, line, fields) do
    case {text(fields["id"]), text(fields["say"])} do
      {nil, _say} -> {:error, finding(line, "a next step names no id")}
      {id, nil} -> {:error, finding(line, "next step #{id} has nothing to say")}
      {id, say} -> {:ok, %{line: line, id: id, say: say}}
    end
  end

  defp shaped(:webhooks, line, fields) do
    case {text(fields["path"]), text(fields["secret"])} do
      {"/" <> _rest = path, secret} ->
        if secret == nil or secret =~ @name,
          do: {:ok, %{line: line, path: path, secret: secret}},
          else:
            {:error,
             finding(line, "webhook #{path} names secret #{secret}, not an upper case name")}

      {nil, _secret} ->
        {:error, finding(line, "a webhook entry names no path")}

      {path, _secret} ->
        {:error, finding(line, "webhook #{path} must be a path starting with /")}
    end
  end

  defp pattern(nil, _line, _name), do: {:ok, nil}

  defp pattern(source, line, name) when is_binary(source) do
    case Regex.compile(source) do
      {:ok, _regex} ->
        {:ok, source}

      {:error, _reason} ->
        {:error, finding(line, "secret #{name} has a pattern that does not compile")}
    end
  end

  defp pattern(_other, line, name),
    do: {:error, finding(line, "secret #{name} has a pattern that is not text")}

  defp name(fields, line, kind) do
    case text(fields["name"]) do
      nil ->
        {:error, finding(line, "a #{kind} entry names no name")}

      name ->
        if name =~ @name,
          do: {:ok, name},
          else:
            {:error, finding(line, "#{kind} #{name} must be upper case letters, digits and _")}
    end
  end

  defp text(nil), do: nil
  defp text(""), do: nil
  defp text(value) when is_binary(value), do: value
  defp text(value) when is_number(value) or is_boolean(value), do: to_string(value)
  defp text(_value), do: nil

  defp finding(line, message), do: %{line: line, message: message}
end
