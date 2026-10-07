defmodule AxonnKit do
  @moduledoc """
  What the generators share: the application's names, its base, and the
  edits that leave a file unchanged when what they add is already there.
  """

  @doc "`:app` when pages are LiveViews, `:site` when a controller serves them."
  def base(igniter) do
    if Igniter.exists?(igniter, Path.join(web_dir(igniter), "live.ex")), do: :app, else: :site
  end

  def app(igniter), do: Igniter.Project.Application.app_name(igniter)

  def prefix(igniter), do: Igniter.Project.Module.module_name_prefix(igniter)

  def web(igniter), do: Module.concat([inspect(prefix(igniter)) <> "Web"])

  def domain(igniter), do: Module.concat(prefix(igniter), Content)

  def resource(igniter, name), do: Module.concat([domain(igniter), name])

  def repo(igniter), do: Module.concat(prefix(igniter), Repo)

  def web_dir(igniter), do: "lib/#{app(igniter)}_web"

  def router(igniter), do: Module.concat(web(igniter), Router)

  @doc "The page name a path is served under: `/` is `home`, `/team/new` is `team_new`."
  def slug("/"), do: "home"

  def slug(path) do
    path
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "_")
    |> String.trim("_")
    |> case do
      "" -> "home"
      slug -> slug
    end
  end

  @reserved ~w(do end fn true false nil when and or not in catch rescue after else)

  @doc """
  `name` as a function or field name, hyphens read as underscores. Anything
  else that is not a lowercase letter followed by lowercase letters, digits
  and underscores stops the generator with a message saying so.
  """
  def identifier!(name) do
    identifier = name |> to_string() |> String.replace("-", "_")

    if identifier =~ ~r/\A[a-z][a-z0-9_]*\z/ and identifier not in @reserved do
      identifier
    else
      Mix.raise(
        "#{inspect(to_string(name))} cannot be a name in code: use a lowercase letter " <>
          "followed by lowercase letters, digits and underscores, and no Elixir keyword."
      )
    end
  end

  def table(entity), do: entity |> Macro.underscore() |> String.replace("/", "_") |> plural()

  defp plural(word) do
    cond do
      String.ends_with?(word, ~w(s x z ch sh)) -> word <> "es"
      String.match?(word, ~r/[^aeiou]y$/) -> String.slice(word, 0..-2//1) <> "ies"
      true -> word <> "s"
    end
  end

  def humanize(name),
    do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()

  def camelize(name), do: Macro.camelize(to_string(name))

  @doc """
  Replaces the first match of `pattern` in `path` with `replacement`, unless
  the file already contains `present`. A file that lacks `pattern` is left
  as it is and named in a notice. With a regex `pattern`, `replacement` may
  be a function of the match and its captures, as `Regex.replace/4` takes.
  """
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
  def browser_routes(igniter, present, routes) do
    insert(
      igniter,
      web_dir(igniter) <> "/router.ex",
      present,
      "    pipe_through :browser\n",
      "    pipe_through :browser\n\n" <> Enum.map_join(List.wrap(routes), &("    " <> &1 <> "\n"))
    )
  end

  @doc "Adds `addition` to the end of `path` unless it already contains `present`."
  def append(igniter, path, present, addition) do
    cond do
      contains?(igniter, path, present) ->
        igniter

      Igniter.exists?(igniter, path) ->
        igniter
        |> Igniter.include_existing_file(path)
        |> Igniter.update_file(path, fn source ->
          Rewrite.Source.update(source, :content, &(String.trim_trailing(&1) <> "\n" <> addition))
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
  def create_once(igniter, path, contents) do
    if Igniter.exists?(igniter, path),
      do: igniter,
      else: Igniter.create_new_file(igniter, path, contents)
  end

  @doc """
  Writes `module` once, where Igniter keeps such a module, so a later run
  finds it there. A module already defined anywhere is the application's.
  """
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
  def module_path(igniter, module) do
    case Igniter.Project.Module.find_module(igniter, module) do
      {:ok, {_igniter, source, _zipper}} -> Rewrite.Source.get(source, :path)
      {:error, _igniter} -> Igniter.Project.Module.proper_location(igniter, module)
    end
  end

  @doc "Queues `mix ash.codegen` so the change has its migration."
  def codegen(igniter, name), do: Igniter.add_task(igniter, "ash.codegen", [name])

  @doc """
  The value a test fills an input of `type` with, as source.
  """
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
end
