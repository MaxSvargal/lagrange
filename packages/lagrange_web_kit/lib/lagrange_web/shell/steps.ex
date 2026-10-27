defmodule LagrangeWeb.Shell.Steps do
  @moduledoc """
  A run's steps with their state and the history of their answers
  (`studio/FR-411`). A stale step is marked and keeps its previous result.
  """
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.Artifact
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.Type

  attr :steps, :list,
    required: true,
    doc: "`%{key, label, state, result, history: [%{action, actor, at}]}`, `history` oldest first"

  attr :panes, Panes, default: %Panes{}

  def steps(assigns) do
    ~H"""
    <ol data-part="steps" class="flex flex-col gap-ax-100">
      <li
        :for={step <- @steps}
        data-part="step"
        data-step={step.key}
        data-state={step.state}
        class="flex flex-col gap-ax-050"
      >
        <span class="flex items-center gap-ax-075">
          <span>{Map.get(step, :label) || step.key}</span>
          <span data-part="step-state" class={if step.state == :stale, do: "text-warning"}>
            {state_label(step.state)}
          </span>
        </span>
        <Artifact.artifact :if={Map.get(step, :result)} artifact={step.result} panes={@panes} />
        <ul :if={Map.get(step, :history, []) != []} data-part="step-history" class={Type.at(:body)}>
          <li :for={answer <- step.history} data-part="step-answer" data-action={answer.action}>
            {answer.action} · {answer.actor} · <time datetime={answer.at}>{answer.at}</time>
          </li>
        </ul>
      </li>
    </ol>
    """
  end

  defp state_label(:stale), do: dgettext("vocabulary", "Stale")
  defp state_label(:pending), do: dgettext("vocabulary", "Waiting")
  defp state_label(:running), do: dgettext("vocabulary", "Running")
  defp state_label(:done), do: dgettext("vocabulary", "Done")
  defp state_label(:failed), do: dgettext("vocabulary", "Failed")
  defp state_label(other), do: to_string(other)
end
