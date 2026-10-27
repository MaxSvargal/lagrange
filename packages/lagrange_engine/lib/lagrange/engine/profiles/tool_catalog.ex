defmodule Lagrange.Engine.Profiles.ToolCatalog do
  @moduledoc """
  Every tool a profile may name, with the harness that provides it and one
  line on what it does, and the platform tools each subject's stage grant
  can hold (`admin-console/FR-042`, `agents/FR-305`).

  Built-in tools are `Lagrange.Engine.Models.builtin_tools/0`; the CLI's
  `--tools default` is all of them. Platform tools are the grants' tools,
  served to the CLI over MCP.
  """

  alias Lagrange.Engine.Profiles.Changes.Validate
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.StageTools
  alias Lagrange.Engine.Models
  alias Lagrange.Engine.Grants

  @type harness :: :claude_code | :platform_mcp
  @type tool :: %{name: String.t(), harness: harness(), description: String.t()}

  @descriptions %{
    "Bash" => "Runs shell commands in the agent's workspace.",
    "Edit" => "Replaces an exact string in a file.",
    "Glob" => "Finds files by name pattern.",
    "Grep" => "Searches file contents by regular expression.",
    "LS" => "Lists a directory.",
    "MultiEdit" => "Applies several edits to one file at once.",
    "NotebookEdit" => "Edits a Jupyter notebook cell.",
    "NotebookRead" => "Reads a Jupyter notebook.",
    "Read" => "Reads a file.",
    "Task" => "Starts a sub-agent for a bounded task.",
    "TodoWrite" => "Keeps the agent's own task list.",
    "WebFetch" => "Fetches a URL through the egress proxy.",
    "WebSearch" => "Searches the web.",
    "Write" => "Writes a whole file.",
    "find_images" => "Searches the platform's licensed photo sources.",
    "find_illustrations" => "Searches the platform's illustration sets.",
    "generate_image" => "Generates an image and keeps it as the project's asset.",
    "inspect_app" => "Reads the running application's pages, logs and state.",
    "render" => "Renders a page and returns a screenshot.",
    "save_template" => "Saves the open design as a template.",
    "add_pages" => "Adds pages to the chosen design before the build.",
    "build_app" => "Builds the chosen design into the application.",
    "test" => "Runs the application's own tests, or some files of them.",
    "compile" => "Compiles the application and says whether a migration is pending.",
    "check" => "Runs the platform's proof: compile, migrations, routes and acceptance tests.",
    "generate" => "Runs one of the application's lagrange_gen generators.",
    "scaffold" => "Builds a scaffold recipe into the application, compiles it and reports.",
    "install" => "Installs a feature from the platform's catalog into the application.",
    "set_setting" => "Changes the value of a setting the application declares.",
    "vendor_js" => "Vendors a pinned, integrity-checked npm file into assets/vendor."
  }

  @harness_labels %{
    claude_code: "Claude Code CLI built-in",
    platform_mcp: "Platform tool (MCP)"
  }

  @doc "The built-in CLI tools, each described."
  @spec builtin() :: [tool()]
  def builtin, do: Enum.map(Models.builtin_tools(), &tool(&1, :claude_code))

  @doc "The CLI's own default set (`--tools default`): every built-in tool."
  @spec harness_default() :: [String.t()]
  def harness_default, do: Models.builtin_tools()

  @doc "Every platform tool, each described."
  @spec platform() :: [tool()]
  def platform, do: Enum.map(Validate.platform_tools(), &tool(&1, :platform_mcp))

  @doc "The words for a harness."
  @spec harness_label(harness()) :: String.t()
  def harness_label(harness), do: Map.fetch!(@harness_labels, harness)

  @doc "The platform tools `subject`'s stage grant can hold."
  @spec grantable_platform_tools(Subjects.subject()) :: [String.t()]
  def grantable_platform_tools(subject) do
    case Subjects.kind(subject) do
      :role -> subject |> Subjects.step() |> StageTools.granted() |> Map.keys() |> Enum.sort()
      :item -> Grants.ceilings(:variant) |> Map.keys() |> Enum.sort()
      _other -> []
    end
  end

  @doc "Why `subject` may not hold platform tool `name`, or `nil` when it may."
  @spec refusal(Subjects.subject(), String.t()) :: String.t() | nil
  def refusal(subject, name) do
    if name in grantable_platform_tools(subject),
      do: nil,
      else: "the #{subject} stage's grant does not hold #{name}"
  end

  defp tool(name, harness),
    do: %{name: name, harness: harness, description: Map.get(@descriptions, name, "")}
end
