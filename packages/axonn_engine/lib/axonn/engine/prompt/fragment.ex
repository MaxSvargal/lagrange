defmodule Axonn.Engine.Prompt.Fragment do
  @moduledoc """
  Every string a model reads that is not a role's or a lane's method
  (`agents/FR-294`): the resume
  and section fragments, the reply contract's words, the re-ask, the
  conversation reader's prompt, the capture roles' prompts and the design
  tools' descriptions. Each is a subject with a shipped template under
  `prompt/shipped/<subject>.md`, versioned like any other
  (`Axonn.Engine.Prompt.Subject`).

  A subject with one text holds it whole, as call `text`. One with several
  (a capture role's prompts, a tool's description and each parameter's)
  splits them with the `<!-- prompt: CALL -->` lines a `method.md` uses. In
  both, the newline that ends the file, or that precedes the next marker,
  is the file's and not the text's.

  Every template is parsed, and held to the variables its call declares,
  when this module compiles: a subject with no shipped template, or one
  that reads a variable it does not declare, fails the build.

  What stays code: the boundary note, the reply's keys
  and skeleton (handed in as `{{ keys }}`), the tools' names and input
  schemas, and which variables a template may read.
  """

  alias Axonn.Engine.Profiles
  alias Axonn.Engine.Prompt
  alias Axonn.Engine.Prompt.Selected
  alias Axonn.Engine.Prompt.Template

  @dir Path.join(__DIR__, "shipped")

  @declared %{
    "fragment.task.stands" => %{"text" => []},
    "fragment.resume.out_of_room" => %{"text" => []},
    "fragment.resume.paused" => %{"text" => []},
    "fragment.section.changed" => %{"text" => []},
    "fragment.section.directives" => %{"text" => [:directives]},
    "fragment.section.conversation" => %{"text" => [:turns]},
    "fragment.section.design_issues" => %{"text" => [:issues]},
    "fragment.section.materialized_design" => %{"text" => []},
    "fragment.section.direction" => %{"text" => [:direction]},
    "fragment.section.build" => %{"text" => [:render, :items]},
    "fragment.section.build.missing" => %{"text" => [:missing]},
    "fragment.section.tool_labels" => %{"text" => []},
    "fragment.contract" => %{"text" => [:keys, :person_language]},
    "fragment.contract.schema" => %{"text" => [:person_language]},
    "fragment.language" => %{"text" => [:language]},
    "fragment.reask" => %{"text" => []},
    "reader.progress" => %{"text" => [:role, :phase, :body]},
    "reader.size" => %{"text" => [:pages, :body]},
    "reader.waiting" => %{"text" => [:objective, :language]},
    "capture.analyst" => %{"analyze" => [:url, :site_types, :industries, :styles]},
    "capture.scripts" => %{"analyze" => [:url]},
    "capture.adapter" => %{
      "build" => [:url, :listing, :tailwind_cdn],
      "fix" => [:url],
      "fix_unchanged" => [],
      "steps" => [],
      "continue" => [],
      "continue_fix" => []
    },
    "tool.find_images" => %{
      "description" => [],
      "query" => [],
      "orientation" => [],
      "count" => []
    },
    "tool.find_illustrations" => %{
      "description" => [],
      "query" => [],
      "kind" => [],
      "count" => [:default_count]
    },
    "tool.generate_image" => %{
      "description" => [],
      "description_variant" => [],
      "description_run" => [],
      "prompt" => [],
      "aspect" => [],
      "size" => [],
      "edit" => [],
      "name" => []
    },
    "tool.inspect_app" => %{
      "description" => [],
      "filter" => [],
      "lines" => [:max_lines],
      "environment_id" => []
    },
    "tool.render" => %{
      "description" => [],
      "description_run" => [:look_dir],
      "path" => [],
      "route" => [],
      "widths" => [],
      "scroll" => [],
      "reduced_motion" => []
    },
    "tool.save_template" => %{"description" => [], "note" => []},
    "tool.add_pages" => %{"description" => [], "pages" => []},
    "tool.build_app" => %{"description" => []},
    "tool.compare" => %{"description" => []},
    "tool.test" => %{"description" => [], "paths" => []},
    "tool.compile" => %{"description" => []},
    "tool.check" => %{"description" => []},
    "tool.generate" => %{"description" => [], "name" => [], "args" => []},
    "tool.scaffold" => %{"description" => [], "recipe" => []},
    "tool.install" => %{"description" => [], "item" => []},
    "tool.set_setting" => %{"description" => [], "name" => [], "value" => []},
    "tool.vendor_js" => %{"description" => [], "package" => [], "version" => []}
  }

  for subject <- Map.keys(@declared), do: @external_resource(Path.join(@dir, subject <> ".md"))

  {shipped, templates} = Axonn.Engine.Prompt.Shipped.load!(@dir, @declared)
  @shipped shipped
  @templates templates

  @doc "Every fragment, reader, capture and tool subject."
  @spec subjects() :: [String.t()]
  def subjects, do: @declared |> Map.keys() |> Enum.sort()

  @doc "Each of `subject`'s calls and the variables it may read, or `nil`."
  @spec declaration(String.t()) :: %{String.t() => [atom()]} | nil
  def declaration(subject), do: Map.get(@declared, subject)

  @doc "`subject`'s shipped texts by call, or `nil`."
  @spec shipped(String.t()) :: %{String.t() => String.t()} | nil
  def shipped(subject), do: Map.get(@shipped, subject)

  @doc """
  `subject`'s `call` rendered with `assigns`, from the version `source`
  names: a `%Selected{}`, the registry a launch read
  (`Axonn.Engine.Profiles.Context`), or `nil` for the shipped text. A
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
    template = Prompt.template(source, call) || Map.fetch!(@templates, {subject, call})
    Template.render!(template, Map.new(assigns), "#{subject} #{call}")
  end
end
