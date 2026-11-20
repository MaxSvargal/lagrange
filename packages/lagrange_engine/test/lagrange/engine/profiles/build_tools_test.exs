defmodule Lagrange.Engine.Profiles.BuildToolsTest do
  @moduledoc "A role that works in the run's workspace ships with `Agent` (`agents/FR-550`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Engine.Profiles.Defaults

  defmodule Coder do
    @moduledoc false
    use Lagrange.Engine.Roles.Base, role: :coder

    @impl true
    def job, do: "build: change the workspace"

    @impl true
    def reads, do: ["objective"]

    @impl true
    def plan(_input, _context), do: {:ok, %{}}

    @impl true
    def self_check(_plan, _input, _context), do: {:ok, :passed, %{}}

    @impl true
    def execute(_plan, _input, _context), do: {:ok, %{}}
  end

  defmodule Prepare do
    @moduledoc false
    use Lagrange.Engine.Roles.Base, role: :prepare

    @impl true
    def job, do: "build: prepare the workspace"

    @impl true
    def reads, do: ["objective"]

    @impl true
    def plan(_input, _context), do: {:ok, %{}}

    @impl true
    def self_check(_plan, _input, _context), do: {:ok, :passed, %{}}

    @impl true
    def execute(_plan, _input, _context), do: {:ok, %{}}
  end

  defmodule Ready do
    @moduledoc false
    @behaviour Lagrange.Engine.Check

    @impl true
    def judge(_artifact, _context), do: {:passed, %{}}

    def workspace(_run, _stage), do: {:ok, %{}}
  end

  defmodule Build do
    @moduledoc false
    use Lagrange.Engine.Flow

    pipeline_name(:workspace_build)

    roles do
      role(:prepare, module: Prepare, label: "Preparing", description: "Prepares the workspace.")
      role(:coder, module: Coder, label: "Coding", description: "Changes the workspace.")
    end

    artifacts do
      artifact :workspace do
        label("Workspace")
        stored(:inline)
        extract({Ready, :workspace})
      end
    end

    checks do
      check(:workspace_ready, judges: :workspace, implementation: Ready)
    end

    pipeline do
      workspace_precondition(:workspace_ready)
      stage(:prepare, next: {:role, :coder}, produces: [:workspace])
      stage(:coder, next: :complete, preconditions: [:workspace_ready])
    end

    routes do
      route(:build, start: :prepare)
    end
  end

  defmodule Registry do
    @moduledoc false
    use Lagrange.Engine.Registry, default: Build, pipelines: [Build]
  end

  @tag scenario: "agents/FR-550/S1"
  test "a workspace role's shipped built-in tools hold Agent; a role outside the workspace keeps default" do
    engine = Application.get_env(:lagrange_engine, Lagrange.Engine, [])
    with_config(:lagrange_engine, %{Lagrange.Engine => Keyword.put(engine, :pipelines, Registry)})

    tools = Defaults.for("coder.execute").tools
    assert is_list(tools)
    assert "Agent" in tools
    assert "Task" not in tools

    assert Defaults.for("prepare.execute").tools == :default
  end
end
