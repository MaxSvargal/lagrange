if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.ReusePipeline do
    @moduledoc false
    use Lagrange.Engine.Flow

    alias Lagrange.Engine.Test.ReuseHooks

    pipeline_name(:reuse_probe)

    roles do
      role(:render,
        label: "Rendering",
        description: "Renders the instruction with a counting tool.",
        not_implemented: "a probe: its stage runs a tool"
      )

      role(:render_object,
        label: "Rendering to an object",
        description: "Renders the instruction into stored bytes with a counting tool.",
        not_implemented: "a probe: its stage runs a tool"
      )

      role(:draft,
        module: Lagrange.Engine.Test.CountingModel,
        shared?: true,
        label: "Drafting",
        description: "Drafts the instruction without calling a model."
      )

      role(:snap,
        label: "Snapping",
        description: "Snaps a record it cannot record with a counting tool.",
        not_implemented: "a probe: its stage runs a tool"
      )
    end

    tools do
      tool :counting do
        implementation(Lagrange.Engine.Test.CountingTool)
      end
    end

    artifacts do
      artifact :render do
        label("Render")
        stored(:inline)
        reuse(:by_key)
        extract({ReuseHooks, :product})
      end

      artifact :render_object do
        label("Rendered bytes")
        stored(:object)
        reuse(:by_key)
        extract({ReuseHooks, :bytes})
      end

      artifact :draft_copy do
        label("Draft copy")
        stored(:inline)
        extract({ReuseHooks, :draft})
      end

      artifact :shot do
        label("Shot")
        stored(:unrecorded)
        reason("a live screenshot the probe never keeps")
        supplied(true)
        fingerprint({ReuseHooks, :shot})
      end

      artifact :snap do
        label("Snap")
        stored(:inline)
        reuse(:by_key)
        extract({ReuseHooks, :product})
      end
    end

    pipeline do
      stage(:render, next: :complete, executor: {:tool, :counting}, produces: [:render])

      stage(:render_object,
        next: :complete,
        executor: {:tool, :counting},
        produces: [:render_object]
      )

      stage(:draft, next: :complete, produces: [:draft_copy])

      stage(:snap,
        next: :complete,
        executor: {:tool, :counting},
        consumes: [:shot],
        produces: [:snap]
      )
    end

    routes do
      route(:reuse_probe, start: :render)
    end
  end

  defmodule Lagrange.Engine.Test.ReuseHooks do
    @moduledoc false

    @doc false
    def product(_run, stage), do: {:ok, Map.fetch!(stage.output, to_string(stage.role))}

    @doc false
    def draft(_run, stage), do: {:ok, Map.fetch!(stage.output, "draft")}

    @doc false
    def bytes(_run, stage),
      do: {:ok, {"application/json", Jason.encode!(Map.fetch!(stage.output, "render_object"))}}

    @doc false
    def shot(run, _stage) do
      if String.contains?(run.instruction || "", "broken"),
        do: {:error, :record_unreachable},
        else: {:ok, "shot:" <> (run.instruction || "")}
    end

    @doc "Tells the process that started the call that `executor` ran `role`."
    def report(executor, role) do
      caller = :"$callers" |> Process.get([self()]) |> List.last()
      send(caller, {:executed, executor, Map.get(%{render_object: :render}, role, role)})
    end
  end

  defmodule Lagrange.Engine.Test.CountingTool do
    @moduledoc false
    @behaviour Lagrange.Engine.Tool

    alias Lagrange.Engine.Test.ReuseHooks

    @impl true
    def executor_id, do: :counting

    @impl true
    def version, do: "1"

    @impl true
    def timeout, do: 30_000

    @impl true
    def run(_consumed, context) do
      stage = Lagrange.Engine.get_stage!(context.stage_id, authorize?: false)
      ReuseHooks.report(:counting, stage.role)
      {:ok, %{stage.role => %{"made_from" => stage.input["instruction"]}}}
    end
  end

  defmodule Lagrange.Engine.Test.CountingModel do
    @moduledoc false
    use Lagrange.Engine.Roles.Base, role: :draft

    alias Lagrange.Engine.Test.ReuseHooks

    @impl true
    def job, do: "reuse probe: draft the instruction"

    @impl true
    def reads, do: ["instruction"]

    @impl true
    def plan(input, _context), do: {:ok, %{"steps" => [], "objective" => input["instruction"]}}

    @impl true
    def self_check(_plan, _input, _context),
      do: {:ok, :passed, %{"checked" => "nothing to check"}}

    @impl true
    def execute(_plan, input, context) do
      ReuseHooks.report(:counting_model, context.stage.role)

      {:ok,
       %{
         "summary" => input["instruction"] || "",
         "draft" => %{"text" => input["instruction"], "nonce" => System.unique_integer()}
       }}
    end
  end
end
