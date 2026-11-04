if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.FixtureProduct.Sections do
    @moduledoc "The writer's prompt sections: the report's outline and the reviewer's notes."
    @behaviour Lagrange.Engine.Roles.PromptSections

    @impl Lagrange.Engine.Roles.PromptSections
    def sections, do: [outline: :build, notes: :conversation]

    @impl Lagrange.Engine.Roles.PromptSections
    def section(:outline, %{stage: %{input: %{"outline" => %{"title" => title}}}}),
      do: "The report's outline is titled #{title}."

    def section(:notes, %{stage: %{input: %{"notes" => [_ | _] = notes}}}),
      do: "The reviewer noted:\n" <> Enum.map_join(notes, "\n", &"- #{&1["detail"]}")

    def section(_name, _context), do: ""
  end

  defmodule Lagrange.Engine.Test.FixtureProduct do
    @moduledoc """
    The product a package test runs (`testing/FR-007`, `testing/FR-312`): one
    pipeline, two roles, a check, a gate, an artifact type, a notification
    subject and a meter, all in neutral words. `:report_writer` writes a
    `:report`, `:report_written` judges it, the run parks on `:report_review`,
    and `:report_signer` ends it. Route `:report` runs both roles, `:signing`
    starts at the signer, and `:imported` is parked.
    """
    @moduledoc tier: :public
    use Lagrange.Engine.Flow

    pipeline_name(:fixture)

    roles do
      role(:report_writer,
        module: Lagrange.Engine.Test.FixtureProduct.Writer,
        label: "Writing the report",
        description: "Writes the report the instruction asks for."
      )

      role(:report_signer,
        module: Lagrange.Engine.Test.FixtureProduct.Signer,
        label: "Signing",
        description: "Signs the reviewed report off."
      )
    end

    artifacts do
      artifact :report do
        label("Report")
        stored(:inline)
        extract({Lagrange.Engine.Test.FixtureProduct.Roles, :report})
      end
    end

    checks do
      check(:report_written,
        judges: :report,
        implementation: Lagrange.Engine.Test.FixtureProduct.ReportWritten
      )
    end

    pipeline do
      stage(:report_writer,
        next: {:role, :report_signer},
        gate: :report_review,
        produces: [:report],
        after: [:report_written]
      )

      stage(:report_signer, next: :complete)
    end

    routes do
      route(:report, start: :report_writer)
      route(:signing, start: :report_signer)
      route(:imported, start: nil, parked: "an imported report ran no stage")
    end

    model do
      role_options(:report_writer,
        prompt: [sections: [Lagrange.Engine.Test.FixtureProduct.Sections]],
        watch: [droughts: true]
      )
    end

    gates do
      gate :report_review do
        label("Review the report before you sign it off")
        description("The report is drafted and waits for a reviewer before it is finished.")
        as(:buttons)
        action(:approve, label: "Approve", style: :primary)
      end
    end
  end

  defmodule Lagrange.Engine.Test.FixtureProduct.Roles do
    @moduledoc "The fixture product's role bodies: no model call, the instruction is the report."

    @doc false
    def plan(input), do: {:ok, %{"steps" => [], "objective" => input["objective"]}}

    @doc false
    def output(input), do: {:ok, %{"summary" => input["objective"] || "", "report" => true}}

    @doc false
    def report(_run, stage), do: {:ok, %{"text" => (stage.output || %{})["summary"]}}
  end

  defmodule Lagrange.Engine.Test.FixtureProduct.ReportWritten do
    @moduledoc "Passes a `:report` that holds text; without one it was not run."
    @behaviour Lagrange.Engine.Check

    @impl true
    def judge(%{id: id, content: %{"text" => text}}, _context)
        when is_binary(text) and text != "",
        do: {:passed, %{"report" => id}}

    def judge(%{id: id}, _context), do: {:failed, %{"report" => id, "reason" => "empty"}}
    def judge(nil, _context), do: {:not_run, :no_report}
  end

  defmodule Lagrange.Engine.Test.FixtureProduct.Writer do
    @moduledoc "Drafts the report from the run's instruction."
    use Lagrange.Engine.Roles.Base, role: :report_writer

    @impl true
    def job, do: "fixture: draft the report"

    @impl true
    def reads, do: ["objective"]

    @impl true
    def plan(input, _context), do: Lagrange.Engine.Test.FixtureProduct.Roles.plan(input)

    @impl true
    def self_check(_plan, _input, _context),
      do: {:ok, :passed, %{"checked" => "nothing to check"}}

    @impl true
    def execute(_plan, input, _context),
      do: Lagrange.Engine.Test.FixtureProduct.Roles.output(input)
  end

  defmodule Lagrange.Engine.Test.FixtureProduct.Signer do
    @moduledoc "Signs the reviewed report off."
    use Lagrange.Engine.Roles.Base, role: :report_signer

    @impl true
    def job, do: "fixture: sign the report off"

    @impl true
    def reads, do: ["objective"]

    @impl true
    def plan(input, _context), do: Lagrange.Engine.Test.FixtureProduct.Roles.plan(input)

    @impl true
    def self_check(_plan, _input, _context),
      do: {:ok, :passed, %{"checked" => "nothing to check"}}

    @impl true
    def execute(_plan, input, _context),
      do: Lagrange.Engine.Test.FixtureProduct.Roles.output(input)
  end

  defmodule Lagrange.Engine.Test.FixtureProduct.Pipelines do
    @moduledoc "The registry naming only the fixture product, for a package with no pipeline of its own."
    use Lagrange.Engine.Registry,
      default: Lagrange.Engine.Test.FixtureProduct,
      pipelines: [Lagrange.Engine.Test.FixtureProduct],
      retired: []
  end
end
