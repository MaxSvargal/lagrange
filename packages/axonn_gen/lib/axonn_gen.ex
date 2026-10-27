defmodule AxonnGen do
  @moduledoc """
  What the generators share: the application's names, its base, and the
  edits that leave a file unchanged when what they add is already there.
  """
  use Boundary, check: [in: false, out: false]

  @doc """
  The `mix.exs` entries of a generated application: `axonn_app` in every
  environment, `axonn_gen` in dev and test (`platform/FR-014`) and
  `axonn_test_kit` in test (`testing/FR-057`) and `gatehouse` in dev and
  test (`verification/FR-066`), each by relative path to its copy under
  `vendor/` (`platform/FR-015`).
  """
  @spec dependencies() :: [String.t()]
  def dependencies,
    do: [
      ~s({:axonn_app, path: "vendor/axonn_app"}),
      ~s({:axonn_gen, path: "vendor/axonn_gen", only: [:dev, :test], runtime: false}),
      ~s({:axonn_test_kit, path: "vendor/axonn_test_kit", only: :test}),
      ~s({:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false})
    ]

  @reserved ~w(do end fn true false nil when and or not in catch rescue after else)

  @doc """
  `name` as a function or field name, hyphens read as underscores. Anything
  else that is not a lowercase letter followed by lowercase letters, digits
  and underscores stops the generator with a message saying so.
  """
  @spec identifier!(String.t() | atom()) :: String.t()
  def identifier!(name) do
    identifier = name |> to_string() |> String.replace("-", "_")

    if AxonnApp.Naming.identifier(identifier) == {:ok, identifier} and identifier not in @reserved do
      identifier
    else
      Mix.raise(
        "#{inspect(to_string(name))} cannot be a name in code: use a lowercase letter " <>
          "followed by lowercase letters, digits and underscores, and no Elixir keyword."
      )
    end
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
    page controller, `:app` when it is a LiveView, else `base/1`
    (`design/FR-369`).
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

    @doc "The router module, `MyAppWeb.Router`."
    @spec router(Igniter.t()) :: module()
    def router(igniter), do: Module.concat(web(igniter), Router)

    @doc "`web/1`, `domain/1` and `repo/1` in one map."
    @spec names(Igniter.t()) :: %{web: module(), domain: module(), repo: module()}
    def names(igniter), do: %{web: web(igniter), domain: domain(igniter), repo: repo(igniter)}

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

    defp replace(content, %Regex{} = pattern, replacement) when is_function(replacement),
      do: Regex.replace(pattern, content, replacement, global: false)

    defp replace(content, %Regex{} = pattern, replacement),
      do: Regex.replace(pattern, content, fn _match -> replacement end, global: false)

    defp replace(content, pattern, replacement),
      do: String.replace(content, pattern, replacement, global: false)

    @doc "Whether `path` exists and contains `text`, a string or a regex."
    @spec contains?(Igniter.t(), Path.t(), String.t() | Regex.t()) :: boolean()
    def contains?(igniter, path, text) do
      igniter = Igniter.include_existing_file(igniter, path)

      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> text_in?(Rewrite.Source.get(source, :content), text)
        _missing -> false
      end
    end

    defp text_in?(content, %Regex{} = pattern), do: Regex.match?(pattern, content)
    defp text_in?(content, text), do: String.contains?(content, text)

    @doc "Writes `path` once; a file already there is the application's and is kept."
    @spec create_once(Igniter.t(), Path.t(), String.t()) :: Igniter.t()
    def create_once(igniter, path, contents) do
      if Igniter.exists?(igniter, path),
        do: igniter,
        else: Igniter.create_new_file(igniter, path, contents)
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
  end
end
