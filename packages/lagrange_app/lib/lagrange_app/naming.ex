defmodule LagrangeApp.Naming do
  @moduledoc """
  Every name an application derives, derived once, for the platform and the
  generators alike.
  """
  @moduledoc tier: :public

  @irregular %{
    "person" => "people",
    "child" => "children",
    "man" => "men",
    "woman" => "women",
    "mouse" => "mice",
    "goose" => "geese",
    "foot" => "feet",
    "tooth" => "teeth",
    "ox" => "oxen",
    "datum" => "data",
    "medium" => "media",
    "analysis" => "analyses",
    "crisis" => "crises",
    "thesis" => "theses",
    "leaf" => "leaves",
    "knife" => "knives",
    "life" => "lives",
    "wife" => "wives",
    "half" => "halves",
    "wolf" => "wolves",
    "hero" => "heroes",
    "potato" => "potatoes",
    "tomato" => "tomatoes",
    "quiz" => "quizzes",
    "news" => "news",
    "series" => "series",
    "species" => "species",
    "sheep" => "sheep",
    "fish" => "fish",
    "information" => "information",
    "equipment" => "equipment"
  }

  @doc "The irregular plurals the table rule knows, singular to plural."
  def irregular, do: @irregular

  @doc "The snake-cased singular a field, a module file and a `belongs_to` are named from."
  def slug(name) do
    name
    |> to_string()
    |> Macro.underscore()
    |> String.replace(~r/[^a-z0-9_]+/, "_")
    |> String.replace(~r/_+/, "_")
  end

  @doc "`name` as an identifier written into source, or `:error` when it cannot be one."
  def identifier(name) do
    case name |> to_string() |> String.replace("-", "_") |> slug() |> String.trim("_") do
      "" -> :error
      <<first, _rest::binary>> = identifier when first in ?a..?z -> {:ok, identifier}
      _leading_digit -> :error
    end
  end

  @doc "The plural table an entity is stored in: `Day` is `days`, `Person` is `people`."
  def table(name) do
    {head, last} = name |> slug() |> split_last()
    head <> plural(last)
  end

  defp split_last(slug) do
    case Regex.run(~r/\A(.*_)?([^_]*)\z/, slug) do
      [_all, head, last] -> {head, last}
      [_all, last] -> {"", last}
    end
  end

  defp plural(word) do
    cond do
      Map.has_key?(@irregular, word) -> @irregular[word]
      String.ends_with?(word, ~w(s x z ch sh)) -> word <> "es"
      String.match?(word, ~r/[^aeiou]y\z/) -> String.slice(word, 0..-2//1) <> "ies"
      true -> word <> "s"
    end
  end

  @doc "The domain function that lists an entity's rows."
  def list_function(name), do: "list_" <> table(name)

  @doc "The domain function that reads one row of an entity."
  def get_function(name), do: "get_" <> slug(name)

  @doc "The resource module of `entity` in `app`'s content domain, as source."
  def module(app, entity),
    do: Macro.camelize(to_string(app)) <> ".Content." <> Macro.camelize(slug(entity))

  @doc "The content domain of `app`, as source."
  def domain(app), do: Macro.camelize(to_string(app)) <> ".Content"

  @typedoc "The module prefix as source and the modules derived from it."
  @type names :: %{
          prefix: String.t(),
          web: module(),
          domain: module(),
          repo: module(),
          accounts: module()
        }

  @doc "The module prefix, web, domain, repo and accounts modules of `app`."
  @spec names(atom() | String.t()) :: names()
  def names(app) do
    prefix = Macro.camelize(to_string(app))

    %{
      prefix: prefix,
      web: Module.concat([prefix <> "Web"]),
      domain: Module.concat([prefix, "Content"]),
      repo: Module.concat([prefix, "Repo"]),
      accounts: Module.concat([prefix, "Accounts"])
    }
  end

  @doc "The page name a path is served under: `/` is `home`, `/AboutUs` is `aboutus`."
  def page_slug(path) do
    path
    |> to_string()
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "_")
    |> String.trim("_")
    |> case do
      "" -> "home"
      slug -> slug
    end
  end

  @doc "The path a site-base form posts an operation to."
  def operation_path(slug), do: "/actions/" <> to_string(slug)

  @doc "The base a plan's `render` builds: `live` is `:app`, `plain` is `:site`."
  def base("live"), do: :app
  def base("plain"), do: :site
  def base("controller"), do: :site
  def base(_static), do: :blank

  @doc "The `render` a base is recorded as in a plan."
  def render(:app), do: "live"
  def render(:site), do: "plain"
  def render(_blank), do: "static"

  @doc "`source`, written for `MyApp` and `my_app`, spelled for the module `prefix` and `app`."
  def spell(source, prefix, app) do
    source
    |> String.replace("MyApp", prefix)
    |> String.replace("my_app", app)
  end
end
