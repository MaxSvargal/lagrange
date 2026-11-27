defmodule Lagrange.Engine.Test.EchoPipeline do
  @moduledoc """
  A pipeline that names no product (`agents/FR-396`): `shout` parks on
  `echo_ack`, then `say` ends the run. `whisper` is retired into `say`
  (`agents/FR-395`). `shout` produces `:shouted`, which its `:heard` check
  judges before the gate opens (`agents/FR-411`). Registered in
  `config/test.exs` only.
  """
  use Lagrange.Engine.Flow

  pipeline_name(:echo)

  roles do
    role(:shout,
      module: Lagrange.Engine.Test.EchoRoles.Shout,
      label: "Shouting",
      description: "Repeats the instruction once."
    )

    role(:say,
      module: Lagrange.Engine.Test.EchoRoles.Say,
      label: "Saying",
      description: "Repeats the instruction again."
    )
  end

  artifacts do
    artifact :shouted do
      label("Shouted")
      stored(:inline)
      extract({Lagrange.Engine.Test.EchoRoles, :shouted})
    end
  end

  checks do
    check(:heard, judges: :shouted, implementation: Lagrange.Engine.Test.EchoRoles.Heard)
  end

  pipeline do
    stage(:shout, next: {:role, :say}, gate: :echo_ack, produces: [:shouted], after: [:heard])
    stage(:say, next: :complete)

    retired_stage(:whisper,
      reads_as: :say,
      label: "Whispering",
      description: "Said the instruction quietly before saying it again took its place."
    )
  end

  routes do
    route(:echo, start: :shout)
  end

  lifecycle do
    module(Lagrange.Engine.Test.EchoLifecycle)
  end

  gates do
    gate :echo_ack do
      label("Waiting for you to acknowledge the echo")
      description("The echo said the instruction once and waits before saying it again.")
      as(:buttons)
      action(:approve, label: "Acknowledge", style: :primary)
    end
  end
end

defmodule Lagrange.Engine.Test.EchoLifecycle do
  @moduledoc "Parks and forks nothing, or refuses to when the calling test says so."
  @behaviour Lagrange.Engine.Lifecycle

  @impl true
  def on_pause(_run_id, _opts) do
    case Process.get({__MODULE__, :on_pause}) do
      nil -> {:ok, []}
      refusal -> refusal
    end
  end

  @impl true
  def on_fork(_run_id, _successor_id, _opts),
    do: Process.get({__MODULE__, :on_fork}, :ok)
end

defmodule Lagrange.Engine.Test.EchoRoles do
  @moduledoc "The echo pipeline's roles: no model call, the instruction is the output."

  @doc false
  def plan(input), do: {:ok, %{"steps" => [], "objective" => input["objective"]}}

  @doc false
  def output(input), do: {:ok, %{"summary" => input["objective"] || "", "echo" => true}}

  @doc false
  def shouted(_run, stage), do: {:ok, %{"said" => (stage.output || %{})["summary"]}}
end

defmodule Lagrange.Engine.Test.EchoRoles.Heard do
  @moduledoc """
  Passes on the `:shouted` artifact it is handed; without one it was not run.
  A run named by `hold/2` blocks in the check, after telling the holder.
  """
  @behaviour Lagrange.Engine.Check

  @doc false
  def hold(run_id, holder), do: :persistent_term.put({__MODULE__, run_id}, holder)

  @doc false
  def release(run_id), do: :persistent_term.erase({__MODULE__, run_id})

  @impl true
  def judge(artifact, %{run: %{id: run_id}} = context) do
    case :persistent_term.get({__MODULE__, run_id}, nil) do
      nil ->
        heard(artifact, context)

      holder ->
        send(holder, {__MODULE__, :judging, self()})

        receive do
          {__MODULE__, :released} -> heard(artifact, context)
        end
    end
  end

  defp heard(%{id: id, content: content}, _context),
    do: {:passed, %{"heard" => id, "said" => content["said"]}}

  defp heard(nil, _context), do: {:not_run, :nothing_heard}
end

defmodule Lagrange.Engine.Test.EchoRoles.Shout do
  @moduledoc "Says the run's instruction (`agents/FR-396`)."
  use Lagrange.Engine.Roles.Base, role: :shout

  @impl true
  def job, do: "echo: say the instruction"

  @impl true
  def reads, do: ["objective"]

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.EchoRoles.output(input)
end

defmodule Lagrange.Engine.Test.EchoRoles.Say do
  @moduledoc "Says the run's instruction again (`agents/FR-396`)."
  use Lagrange.Engine.Roles.Base, role: :say

  @impl true
  def job, do: "echo: say the instruction again"

  @impl true
  def reads, do: ["objective"]

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.EchoRoles.output(input)
end
