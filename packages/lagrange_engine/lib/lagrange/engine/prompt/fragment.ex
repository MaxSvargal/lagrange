defmodule Lagrange.Engine.Prompt.Fragment do
  @moduledoc """
  Every string a model reads that is not a role's or a named method's
  (`agents/FR-294`): the resume and section fragments, the reply contract's
  words, the re-ask and the conversation reader's prompt, each a subject with
  a shipped template under `prompt/shipped/<subject>.md`, and the subjects a
  registered pipeline's `fragments` ship from the product's own directory
  (`Lagrange.Engine.Prompt.Fragments`, `platform/FR-038`). Each is versioned
  like any other (`Lagrange.Engine.Prompt.Subject`).

  A subject with one text holds it whole, as call `text`. One with several
  (a role's prompts, a tool's description and each parameter's)
  splits them with the `<!-- prompt: CALL -->` lines a `method.md` uses. In
  both, the newline that ends the file, or that precedes the next marker,
  is the file's and not the text's.

  Every template is parsed, and held to the variables its call declares,
  when this module compiles: a subject with no shipped template, or one
  that reads a variable it does not declare, fails the build.

  A reader's input is the person's own text, fenced in the template by a
  tag the template states holds no instruction (`engine/FR-596`). The tag's
  closing mark inside that text is escaped here, before any version
  renders, so the text cannot end its block and a published version cannot
  drop the escaping.

  What stays code: the boundary note, the reply's keys
  and skeleton (handed in as `{{ keys }}`), the tools' names and input
  schemas, and which variables a template may read.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Prompt
  alias Lagrange.Engine.Prompt.Fragments
  alias Lagrange.Engine.Prompt.Selected
  alias Lagrange.Engine.Prompt.Template

  @dir Path.join(__DIR__, "shipped")

  @declared %{
    "fragment.task.stands" => %{"text" => []},
    "fragment.resume.out_of_room" => %{"text" => []},
    "fragment.resume.paused" => %{"text" => []},
    "fragment.resume.sent_back" => %{"text" => []},
    "fragment.section.changed" => %{"text" => []},
    "fragment.section.directives" => %{"text" => [:directives]},
    "fragment.section.conversation" => %{"text" => [:turns]},
    "fragment.section.direction" => %{"text" => [:direction]},
    "fragment.section.tool_labels" => %{"text" => [:language]},
    "fragment.section.voice" => %{"text" => []},
    "fragment.contract" => %{"text" => [:keys, :person_language]},
    "fragment.contract.schema" => %{"text" => [:person_language]},
    "fragment.language" => %{"text" => [:language, :product]},
    "fragment.reask" => %{"text" => []},
    "fragment.reask.schema" => %{"text" => []},
    "reader.progress" => %{"text" => [:role, :phase, :body]},
    "reader.size" => %{"text" => [:pages, :body]},
    "reader.waiting" => %{"text" => [:objective, :language]}
  }

  @fenced %{
    "reader.progress" => {:body, "sentence"},
    "reader.size" => {:body, "sentence"},
    "reader.waiting" => {:objective, "objective"}
  }

  for subject <- Map.keys(@declared), do: @external_resource(Path.join(@dir, subject <> ".md"))

  @own Fragments.build!(@dir, @declared)

  @doc "Every subject the engine and the registered pipelines' `fragments` ship."
  @spec subjects() :: [String.t()]
  def subjects do
    Pipelines.fragment_modules()
    |> Enum.flat_map(&Map.keys(&1.fragments()))
    |> Enum.concat(Map.keys(@own))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "Each of `subject`'s calls and the variables it may read, or `nil`."
  @spec declaration(String.t()) :: %{String.t() => [atom()]} | nil
  def declaration(subject), do: subject |> entry() |> field(:calls)

  @doc "`subject`'s shipped texts by call, or `nil`."
  @spec shipped(String.t()) :: %{String.t() => String.t()} | nil
  def shipped(subject), do: subject |> entry() |> field(:shipped)

  @doc """
  `subject`'s `call` rendered with `assigns`, from the version `source`
  names: a `%Selected{}`, the registry a launch read
  (`Lagrange.Engine.Profiles.Context`), or `nil` for the shipped text. A
  version that cannot be loaded runs the shipped text (`Prompt.select/2`).
  """
  @spec render(
          String.t(),
          String.t(),
          map() | keyword(),
          Selected.t() | Profiles.Context.t() | nil
        ) ::
          String.t()
  def render(subject, call \\ "text", assigns \\ %{}, source \\ nil)

  def render(subject, call, assigns, %Profiles.Context{} = profiles),
    do: render(subject, call, assigns, Prompt.select(subject, profiles))

  def render(subject, call, assigns, source) do
    template = Prompt.template(source, call) || shipped_template!(subject, call)
    Template.render!(template, fence(subject, Map.new(assigns)), "#{subject} #{call}")
  end

  defp fence(subject, assigns) do
    case Map.fetch(@fenced, subject) do
      {:ok, {key, tag}} -> Map.replace_lazy(assigns, key, &escape_close(&1, tag))
      :error -> assigns
    end
  end

  defp escape_close(text, tag) when is_binary(text),
    do: Regex.replace(Regex.compile!("</(?=\\s*#{tag}\\b)", "i"), text, "<\\\\/")

  defp escape_close(other, _tag), do: other

  defp shipped_template!(subject, call) do
    case entry(subject) do
      %{templates: templates} -> Map.fetch!(templates, call)
      nil -> raise ArgumentError, "#{inspect(subject)} is not a shipped prompt subject"
    end
  end

  defp entry(subject) do
    Map.get(@own, subject) ||
      Enum.find_value(Pipelines.fragment_modules(), &Map.get(&1.fragments(), subject))
  end

  defp field(nil, _key), do: nil
  defp field(entry, key), do: Map.fetch!(entry, key)
end
