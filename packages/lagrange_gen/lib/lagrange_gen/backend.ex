defmodule LagrangeGen.Backend do
  @moduledoc """
  The edits that give an application its database: the Ash
  dependencies, the repo in the supervision tree, in each config and in the
  test helper and cases, and the runtime credentials read from the environment. The
  materializer applies them to a fresh tree and `mix lagrange_gen.gen.backend`
  to an existing one, so both write the same bytes.
  """
  @moduledoc tier: :public

  @type edit ::
          {:insert, Path.t(), String.t(), String.t() | Regex.t(), String.t()}
          | {:create, Path.t(), String.t()}
          | {:append, Path.t(), String.t(), String.t()}

  @doc """
  The edits for `app`, whose repo and domain are the modules named. An
  `:insert` replaces the first match of its pattern unless the file already
  holds its marker; a `:create` writes a file that is absent; an `:append`
  adds to the end of a file that lacks its marker.
  """
  @spec edits(String.t(), String.t(), String.t()) :: [edit()]
  def edits(app, repo, domain) do
    [
      {:insert, "mix.exs", "{:ash_postgres,", ~r/\{:lagrange_gen,[^}]*\}/,
       &(&1 <>
           ~s(,\n      {:ash, "~> 3.31"},\n      {:ash_postgres, "~> 2.12"},\n      {:ash_phoenix, "~> 2.3"}))},
      {:insert, ".formatter.exs", ":ash_postgres", "import_deps: [:phoenix",
       "import_deps: [:phoenix, :ash, :ash_postgres"},
      {:insert, "config/config.exs", "ecto_repos:", ~S|import_config "#{config_env()}.exs"|,
       """
       config :#{app}, ecto_repos: [#{repo}]
       config :#{app}, ash_domains: [#{domain}]
       config :ash, default_string_length_count: :codepoints

       import_config "\#{config_env()}.exs"\
       """},
      {:insert, "config/test.exs", "Ecto.Adapters.SQL.Sandbox", ~r/^config :phoenix_test/m,
       """
       config :#{app}, #{repo},
         pool: Ecto.Adapters.SQL.Sandbox,
         queue_target: 5_000,
         queue_interval: 10_000

       config :phoenix_test\
       """},
      {:insert, "lib/#{app}/application.ex", "#{repo},", "{Phoenix.PubSub,",
       "#{repo},\n      {Phoenix.PubSub,"},
      {:insert, "test/test_helper.exs", "Ecto.Migrator", "LagrangeTestKit.start()",
       """
       # The database is the one the platform provisioned for this application, named
       # by `LAGRANGE_DB_*` in `config/runtime.exs`; its role cannot create another.
       LagrangeTestKit.start(
         repos: [#{repo}],
         migrations: [Ecto.Migrator.migrations_path(#{repo})],
         sandbox: :manual
       )\
       """},
      {:insert, "test/support/data_case.ex", "repo:", "use LagrangeTestKit.DataCase",
       "use LagrangeTestKit.DataCase, repo: #{repo}"},
      {:insert, "test/support/conn_case.ex", "repo:", ~r/(use LagrangeTestKit\.ConnCase, [^\n]*)/,
       &(&1 <> ", repo: #{repo}")},
      {:create, "config/runtime.exs", "import Config\n"},
      {:append, "config/runtime.exs", "#{repo},", runtime(app, repo)},
      {:create, "priv/repo/migrations/.gitkeep", ""}
    ]
  end

  @doc "`edit`, written for `my_app`, with every path and text spelled by `spell`."
  def spelled({:insert, path, present, pattern, replacement}, spell),
    do:
      {:insert, spell.(path), spelled(present, spell), spelled(pattern, spell),
       spelled(replacement, spell)}

  def spelled({:create, path, contents}, spell), do: {:create, spell.(path), spell.(contents)}

  def spelled({:append, path, present, addition}, spell),
    do: {:append, spell.(path), spell.(present), spell.(addition)}

  def spelled(%Regex{} = regex, spell),
    do: Regex.compile!(spell.(Regex.source(regex)), Regex.opts(regex))

  def spelled(fun, spell) when is_function(fun, 1), do: &spell.(fun.(&1))
  def spelled(text, spell) when is_binary(text), do: spell.(text)

  @doc "`files`, as `path => contents`, with `edits` applied."
  @spec wire(%{Path.t() => String.t()}, [edit()]) :: %{Path.t() => String.t()}
  def wire(files, edits), do: Enum.reduce(edits, files, &edit/2)

  defp edit({:insert, path, present, pattern, replacement}, files) do
    case files do
      %{^path => content} ->
        if contains?(content, present) or not contains?(content, pattern),
          do: files,
          else: Map.put(files, path, replace(content, pattern, replacement))

      _absent ->
        files
    end
  end

  defp edit({:create, path, contents}, files), do: Map.put_new(files, path, contents)

  defp edit({:append, path, present, addition}, files) do
    case files do
      %{^path => content} ->
        if contains?(content, present),
          do: files,
          else: Map.put(files, path, String.trim_trailing(content) <> "\n" <> addition)

      _absent ->
        files
    end
  end

  @doc "Replaces the first match of `pattern` in `content` with `replacement`."
  def replace(content, %Regex{} = pattern, replacement) when is_function(replacement),
    do: Regex.replace(pattern, content, replacement, global: false)

  def replace(content, %Regex{} = pattern, replacement),
    do: Regex.replace(pattern, content, fn _match -> replacement end, global: false)

  def replace(content, pattern, replacement),
    do: String.replace(content, pattern, replacement, global: false)

  @doc "Whether `content` holds `text`, or matches it when it is a regex."
  def contains?(content, %Regex{} = pattern), do: Regex.match?(pattern, content)
  def contains?(content, text), do: String.contains?(content, text)

  defp runtime(app, repo) do
    """

    db_host = System.fetch_env!("LAGRANGE_DB_HOST")

    db_address =
      if String.starts_with?(db_host, "/"),
        do: [socket_dir: db_host],
        else: [hostname: db_host]

    config :#{app},
           #{repo},
           db_address ++
             [
               port: String.to_integer(System.fetch_env!("LAGRANGE_DB_PORT")),
               database: System.fetch_env!("LAGRANGE_DB_NAME"),
               username: System.fetch_env!("LAGRANGE_DB_USER"),
               password: System.fetch_env!("LAGRANGE_DB_PASSWORD"),
               pool_size: 5
             ]
    """
  end
end
