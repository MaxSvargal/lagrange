defmodule LagrangeGen do
  @moduledoc """
  What the generators share: the application's names, its base, and the
  edits that leave a file unchanged when what they add is already there.
  """
  @moduledoc tier: :extension
  use Boundary, check: [in: false, out: false]

  @doc """
  The `mix.exs` entries of a generated application: `lagrange_app` in every
  environment, `lagrange_resource` in every environment for the
  `Lagrange.Resource` extension (`platform/FR-251`), `lagrange_gen` in dev
  and test (`platform/FR-014`) and `lagrange_test_kit` in test
  (`testing/FR-057`) and `gatehouse` in dev and test (`verification/FR-066`),
  each by relative path to its copy under `vendor/` (`platform/FR-015`).
  """
  @spec dependencies() :: [String.t()]
  def dependencies,
    do: [
      ~s({:lagrange_app, path: "vendor/lagrange_app"}),
      ~s({:lagrange_resource, path: "vendor/lagrange_resource"}),
      ~s({:lagrange_gen, path: "vendor/lagrange_gen", only: [:dev, :test], runtime: false}),
      ~s({:lagrange_test_kit, path: "vendor/lagrange_test_kit", only: :test}),
      ~s({:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false}),
      ~s({:sobelow, "~> 0.15", only: [:dev, :test], runtime: false})
    ]

  @doc """
  `packages`, each a name and its root, with every package their `mix.exs`
  files name by a sibling path, at any depth: the set an application's
  `vendor/` holds for its path entries to resolve (`platform/FR-015`).
  """
  @spec with_siblings([{String.t(), Path.t()}]) :: [{String.t(), Path.t()}]
  def with_siblings(packages) do
    siblings =
      for {_package, root} <- packages,
          [_, name] <-
            Regex.scan(~r{path: "\.\./([a-z_]+)"}, File.read!(Path.join(root, "mix.exs"))),
          name not in Enum.map(packages, &elem(&1, 0)),
          uniq: true,
          do: {name, Path.expand(Path.join("..", name), root)}

    if siblings == [], do: packages, else: with_siblings(packages ++ siblings)
  end

  @reserved ~w(do end fn true false nil when and or not in catch rescue after else)

  @doc """
  `name` as a function or field name, hyphens read as underscores. Anything
  else that is not a lowercase letter followed by lowercase letters, digits
  and underscores stops the generator with a message saying so.
  """
  @spec identifier!(String.t() | atom()) :: String.t()
  def identifier!(name) do
    identifier = name |> to_string() |> String.replace("-", "_")

    if LagrangeApp.Naming.identifier(identifier) == {:ok, identifier} and
         identifier not in @reserved do
      identifier
    else
      Mix.raise(
        "#{inspect(to_string(name))} cannot be a name in code: use a lowercase letter " <>
          "followed by lowercase letters, digits and underscores, and no Elixir keyword."
      )
    end
  end

  @doc """
  The source `inspect(String.to_atom(name))` writes, built without creating
  the atom: a plan's names are model output, and the atom table is never
  collected.
  """
  @spec atom_source(String.t()) :: String.t()
  def atom_source(name) when is_binary(name) do
    case atom_kind(name) do
      {:atom, atom} -> inspect(atom)
      :alias when name in ["Elixir", "Elixir.Elixir"] -> name
      :alias -> alias_source(name)
      :unquoted -> ":" <> name
      :quoted -> ~s(:") <> escape(name) <> ~s(")
    end
  end

  @doc "The source `inspect/1` writes for the list of the atoms `names` name."
  @spec atoms_source([String.t()]) :: String.t()
  def atoms_source(names), do: "[" <> Enum.map_join(names, ", ", &atom_source/1) <> "]"

  @doc """
  The source `inspect/1` writes for a map (`:map`, keys sorted) or keyword
  list (`:keyword`) whose keys are the atoms named by `pairs`' first
  elements and whose values are the source in their second.
  """
  @spec atom_keys_source([{String.t(), String.t()}], :map | :keyword) :: String.t()
  def atom_keys_source(pairs, kind) do
    pairs = if kind == :map, do: Enum.sort(pairs), else: pairs
    keyword? = not Enum.any?(pairs, fn {name, _value} -> String.starts_with?(name, "Elixir.") end)

    inner =
      Enum.map_join(pairs, ", ", fn
        {name, value} when keyword? -> key_source(name) <> " " <> value
        {name, value} when kind == :map -> atom_source(name) <> " => " <> value
        {name, value} -> "{" <> atom_source(name) <> ", " <> value <> "}"
      end)

    if kind == :map, do: "%{" <> inner <> "}", else: "[" <> inner <> "]"
  end

  defp key_source(name) do
    case atom_kind(name) do
      {:atom, atom} -> Macro.inspect_atom(:key, atom)
      :alias -> ~s(") <> name <> ~s(":)
      :unquoted -> name <> ":"
      :quoted -> ~s(") <> escape(name) <> ~s(":)
    end
  end

  defp atom_kind(name) do
    {:module, _} = Code.ensure_loaded(Code.Identifier)
    {:atom, String.to_existing_atom(name)}
  rescue
    ArgumentError -> new_atom_kind(name)
  end

  defp new_atom_kind(name) do
    if name =~ ~r/\AElixir(\.[A-Z][a-zA-Z0-9_]*)*\z/ do
      :alias
    else
      case :elixir_config.identifier_tokenizer().tokenize(String.to_charlist(name)) do
        {:identifier, _acc, [], _, _, special} ->
          if :nfkc in special and :at not in special, do: :quoted, else: :unquoted

        {_kind, _acc, [], _, _, _special} ->
          :unquoted

        _other ->
          :quoted
      end
    end
  end

  defp alias_source("Elixir.Elixir." <> _ = name), do: name
  defp alias_source("Elixir." <> rest), do: rest

  defp escape(name) do
    {escaped, _rest} = Code.Identifier.escape(name, ?")
    escaped
  end

  @doc "`name` as words: `due_date` reads `Due date`."
  @spec humanize(String.t() | atom()) :: String.t()
  def humanize(name),
    do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()

  @doc "`name` as a module name segment: `due_date` reads `DueDate`."
  @spec camelize(String.t() | atom()) :: String.t()
  def camelize(name), do: Macro.camelize(to_string(name))

  @doc """
  The value a test fills an input of `type` with, as source.
  """
  @spec sample(String.t() | atom()) :: String.t()
  def sample(type) do
    case to_string(type) do
      t when t in ~w(integer) -> "1"
      t when t in ~w(float decimal) -> "1.5"
      t when t in ~w(boolean) -> "true"
      t when t in ~w(date) -> "~D[2026-01-01]"
      t when t in ~w(utc_datetime utc_datetime_usec datetime) -> "~U[2026-01-01 00:00:00Z]"
      _text -> ~s("Sample")
    end
  end

  if Code.ensure_loaded?(Igniter) do
    @doc "`:app` when pages are LiveViews, `:site` when a controller serves them."
    @spec base(Igniter.t()) :: :app | :site
    def base(igniter) do
      if Igniter.exists?(igniter, Path.join(web_dir(igniter), "live.ex")), do: :app, else: :site
    end

    @doc """
    How the page at `path` is served: `:site` when the router hands it the
    page controller, `:app` when it is a LiveView, else `base/1`.
    """
    @spec page_base(Igniter.t(), String.t()) :: :app | :site
    def page_base(igniter, path) do
      router = web_dir(igniter) <> "/router.ex"
      quoted = Regex.escape(inspect(path))

      cond do
        contains?(igniter, router, ~r/^\s*get #{quoted}, PageController,/m) -> :site
        contains?(igniter, router, ~r/^\s*live #{quoted}, /m) -> :app
        true -> base(igniter)
      end
    end

    @doc "The application's OTP name."
    @spec app(Igniter.t()) :: atom()
    def app(igniter), do: Igniter.Project.Application.app_name(igniter)

    @doc "The application's module prefix, `MyApp`."
    @spec prefix(Igniter.t()) :: module()
    def prefix(igniter), do: Igniter.Project.Module.module_name_prefix(igniter)

    @doc "The web module, `MyAppWeb`."
    @spec web(Igniter.t()) :: module()
    def web(igniter), do: Module.concat([inspect(prefix(igniter)) <> "Web"])

    @doc "The test module of the operation `slug`, `MyAppWeb.Operations.CreateTaskTest`."
    @spec operation_test(Igniter.t(), String.t() | atom()) :: module()
    def operation_test(igniter, slug),
      do: Module.concat([web(igniter), Operations, camelize(slug) <> "Test"])

    @doc "The domain generated resources join, `MyApp.Content`."
    @spec domain(Igniter.t()) :: module()
    def domain(igniter), do: Module.concat(prefix(igniter), Content)

    @doc "The resource `name` in `domain/1`."
    @spec resource(Igniter.t(), String.t() | atom()) :: module()
    def resource(igniter, name), do: Module.concat([domain(igniter), name])

    @doc "The repo, `MyApp.Repo`."
    @spec repo(Igniter.t()) :: module()
    def repo(igniter), do: Module.concat(prefix(igniter), Repo)

    @doc "The web directory, `lib/my_app_web`."
    @spec web_dir(Igniter.t()) :: String.t()
    def web_dir(igniter), do: "lib/#{app(igniter)}_web"

    @doc "`web/1`, `domain/1` and `repo/1` in one map."
    @spec names(Igniter.t()) :: %{web: module(), domain: module(), repo: module()}
    def names(igniter), do: %{web: web(igniter), domain: domain(igniter), repo: repo(igniter)}

    @doc "`source` with the template's names spelled as the application's."
    @spec spell(Igniter.t(), String.t()) :: String.t()
    def spell(igniter, source),
      do: LagrangeApp.Naming.spell(source, inspect(prefix(igniter)), to_string(app(igniter)))

    @doc """
    Replaces the first match of `pattern` in `path` with `replacement`, unless
    the file already contains `present`. A file that lacks `pattern` is left
    as it is and named in a notice. With a regex `pattern`, `replacement` may
    be a function of the match and its captures, as `Regex.replace/4` takes.
    """
    @spec insert(
            Igniter.t(),
            Path.t(),
            String.t() | Regex.t(),
            String.t() | Regex.t(),
            String.t() | (... -> String.t())
          ) :: Igniter.t()
    def insert(igniter, path, present, pattern, replacement) do
      if contains?(igniter, path, present) do
        igniter
      else
        igniter = Igniter.include_existing_file(igniter, path)

        if Igniter.exists?(igniter, path) and contains?(igniter, path, pattern) do
          Igniter.update_file(igniter, path, fn source ->
            Rewrite.Source.update(source, :content, &replace(&1, pattern, replacement))
          end)
        else
          Igniter.add_notice(
            igniter,
            "#{path} has no place for #{String.trim(to_string(present))}; add it by hand."
          )
        end
      end
    end

    @doc """
    Adds `routes`, one per line, under the router's first `pipe_through
    :browser`, unless the router already contains `present`.
    """
    @spec browser_routes(Igniter.t(), String.t(), String.t() | [String.t()]) :: Igniter.t()
    def browser_routes(igniter, present, routes) do
      insert(
        igniter,
        web_dir(igniter) <> "/router.ex",
        present,
        "    pipe_through :browser\n",
        "    pipe_through :browser\n\n" <>
          Enum.map_join(List.wrap(routes), &("    " <> &1 <> "\n"))
      )
    end

    @doc "Adds `addition` to the end of `path` unless it already contains `present`."
    @spec append(Igniter.t(), Path.t(), String.t() | Regex.t(), String.t()) :: Igniter.t()
    def append(igniter, path, present, addition) do
      cond do
        contains?(igniter, path, present) ->
          igniter

        Igniter.exists?(igniter, path) ->
          igniter
          |> Igniter.include_existing_file(path)
          |> Igniter.update_file(path, fn source ->
            Rewrite.Source.update(
              source,
              :content,
              &(String.trim_trailing(&1) <> "\n" <> addition)
            )
          end)

        true ->
          Igniter.add_notice(igniter, "#{path} does not exist; add #{present} where it belongs.")
      end
    end

    @doc "Whether `path` exists and contains `text`, a string or a regex."
    @spec contains?(Igniter.t(), Path.t(), String.t() | Regex.t()) :: boolean()
    def contains?(igniter, path, text) do
      igniter = Igniter.include_existing_file(igniter, path)

      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> text_in?(Rewrite.Source.get(source, :content), text)
        _missing -> false
      end
    end

    @doc "Writes `path` once; a file already there is the application's and is kept."
    @spec create_once(Igniter.t(), Path.t(), String.t()) :: Igniter.t()
    def create_once(igniter, path, contents) do
      if Igniter.exists?(igniter, path),
        do: igniter,
        else: Igniter.create_new_file(igniter, path, contents)
    end

    @doc """
    Writes the Ash `resource` from `contents`, or, when the application
    already defines it, adds each of `parts` it lacks, so an item extends the
    application's own resource instead of skipping it. A part is
    `{:attribute | :calculation | :identity | :action | :preparation, name, code}`.
    """
    @spec ensure_resource(Igniter.t(), module(), String.t(), [{atom(), atom(), String.t()}]) ::
            Igniter.t()
    def ensure_resource(igniter, resource, contents, parts) do
      case Igniter.Project.Module.module_exists(igniter, resource) do
        {false, igniter} ->
          create_module(igniter, resource, contents)

        {true, igniter} ->
          Enum.reduce(parts, igniter, fn {kind, name, code}, igniter ->
            add_part(igniter, resource, kind, name, code)
          end)
      end
    end

    defp add_part(igniter, resource, :attribute, name, code),
      do: Ash.Resource.Igniter.add_new_attribute(igniter, resource, name, code)

    defp add_part(igniter, resource, :calculation, name, code),
      do: Ash.Resource.Igniter.add_new_calculation(igniter, resource, name, code)

    defp add_part(igniter, resource, :identity, name, code),
      do: Ash.Resource.Igniter.add_new_identity(igniter, resource, name, code)

    defp add_part(igniter, resource, :action, name, code),
      do: Ash.Resource.Igniter.add_new_action(igniter, resource, name, code)

    defp add_part(igniter, resource, :preparation, _name, code) do
      if contains?(
           igniter,
           module_path(igniter, resource),
           String.replace_prefix(code, "prepare ", "")
         ),
         do: igniter,
         else: Ash.Resource.Igniter.add_block(igniter, resource, :preparations, code)
    end

    @doc """
    Writes `module` once, where Igniter keeps such a module, so a later run
    finds it there. A module already defined anywhere is the application's.
    """
    @spec create_module(Igniter.t(), module(), String.t(), Igniter.Project.Module.location_type()) ::
            Igniter.t()
    def create_module(igniter, module, contents, location \\ :source_folder) do
      {exists?, igniter} = Igniter.Project.Module.module_exists(igniter, module)

      if exists?,
        do: igniter,
        else:
          create_once(
            igniter,
            Igniter.Project.Module.proper_location(igniter, module, location),
            contents
          )
    end

    @doc "The file that defines `module`, or where Igniter would put it."
    @spec module_path(Igniter.t(), module()) :: Path.t()
    def module_path(igniter, module) do
      case Igniter.Project.Module.find_module(igniter, module) do
        {:ok, {_igniter, source, _zipper}} -> Rewrite.Source.get(source, :path)
        {:error, _igniter} -> Igniter.Project.Module.proper_location(igniter, module)
      end
    end

    @doc "Queues `mix ash.codegen` so the change has its migration."
    @spec codegen(Igniter.t(), String.t()) :: Igniter.t()
    def codegen(igniter, name), do: Igniter.add_task(igniter, "ash.codegen", [name])

    defp replace(content, %Regex{} = pattern, replacement) when is_function(replacement),
      do: Regex.replace(pattern, content, replacement, global: false)

    defp replace(content, %Regex{} = pattern, replacement),
      do: Regex.replace(pattern, content, fn _match -> replacement end, global: false)

    defp replace(content, pattern, replacement),
      do: String.replace(content, pattern, replacement, global: false)

    defp text_in?(content, %Regex{} = pattern), do: Regex.match?(pattern, content)

    defp text_in?(content, text), do: String.contains?(content, text)
  end
end
