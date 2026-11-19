defmodule LagrangeApp.Probe.Rule do
  @moduledoc """
  The rule a probe finding broke: its stable id, the sentence stating it and
  the one-line fix (`platform/FR-313`). `table/0` is the rule table of
  `usage-rules.md`.
  """
  @moduledoc tier: :internal

  @others ~w(other_visitor other_account other_organization)

  @rules [
    navigation:
      {"every page of the set must be linked from every page's navigation, starting at /",
       "link the page from the shared navigation layout"},
    link_answers:
      {"every link on a page must open a page that answers",
       "point the link at a route the router serves, or add the route"},
    empty_page:
      {"a page must render without error text when nothing has been saved yet",
       "render an empty state when the list is empty instead of reading a missing row"},
    labelled:
      {"every control of a form must have a label a person can read",
       "add a `<label for=...>`, wrap the control in a `<label>`, or give it `aria-label`"},
    not_probed:
      {"a relation is probed only with another owner's row the person may not read",
       "seed a row of another owner so the relation can be probed"},
    form_input:
      {"a create form must render a control for every required input",
       "add an input named after the required input, or rename the input that stands for it"},
    toggle_server_error:
      {"a click on a toggle must answer without a server error",
       "read the server error in the log and fix the toggle's action"},
    delete_server_error:
      {"a click on delete must answer without a server error",
       "read the server error in the log and fix the delete action"},
    submit_server_error:
      {"a submitted form must answer without a server error",
       "read the server error in the log and fix the operation's action"},
    form_served:
      {"every operation must have its form on a page the router serves",
       "draw the form on a served page and bind it with mix lagrange_gen.bind.operation"},
    toggle_saved:
      {"a click on a toggle must save the flipped value",
       "make the toggle submit the row's id and the flipped value"},
    toggle_kept:
      {"a toggled value must still be set after a reload",
       "save the toggle through the operation, not only in the page's state"},
    toggle_served:
      {"every toggle operation must have its control on a page the router serves",
       "draw the toggle's control on a served page and bind it with mix lagrange_gen.bind.operation"},
    delete_removes:
      {"a click on delete must remove the row",
       "make the delete form submit the row's id and remove the row from the page"},
    delete_served:
      {"every delete operation must have its form or button on a page the router serves",
       "draw the delete button on a served page and bind it with mix lagrange_gen.bind.operation"},
    read_scoped:
      {"a read must return only the rows of the person or organization asking",
       "filter the read action by the actor (a policy or a scope on the resource)"},
    row_owned:
      {"every row must belong to someone, so no one can change another's rows",
       "give the resource its owner attribute (visitor, user or organization) and set it on create"},
    row_guarded:
      {"no one may change or delete a row that belongs to someone else",
       "add a policy that authorizes update and destroy only for the row's owner"},
    role_allowed:
      {"a person must not run an operation their role does not allow",
       "add the role check to the operation's policy"},
    plan_granted:
      {"an operation must not run on a plan that does not grant it",
       "gate the operation on the plan's entitlement"},
    framework_text:
      {"a page must never show a framework's error text",
       "show the refusal as a sentence in the form's error place, not the raw error"},
    valid_saved:
      {"a form filled in correctly must be saved",
       "check that the input names match the operation's inputs and that the action accepts them"},
    saved_shown:
      {"after a form is saved, the page must show what was saved",
       "render the saved row on the page the form lands on"},
    invalid_refused:
      {"a form with a blank required input or a value that does not fit must be refused",
       "add allow_nil? false or a constraint to the attribute"},
    refused_stays:
      {"a refused form must stay on its page",
       "render the same page with the errors instead of redirecting"},
    refused_says:
      {"a refused form must say on the page why it was refused",
       "render the operation's errors in the form's error place"},
    refused_keeps:
      {"a refused form must keep what the person typed in its other inputs",
       "set each input's value from the submitted values"},
    unticked_false:
      {"a checkbox left unticked must be saved as false",
       "add a hidden input with value false before the checkbox, under the same name"},
    reload_loads:
      {"the page a form lands on must load again on a reload",
       "redirect to a page a GET serves after the form is saved"},
    saved_kept:
      {"what a form saved must still be shown after a reload",
       "save through the operation and read the rows from the database on load"},
    submit_answers:
      {"a form must answer what was submitted without a fault",
       "read the probe's said text and the log for what the form answered"},
    fault:
      {"the application must answer what the probe did without a fault",
       "read the probe's said text and the log for the fault"}
  ]

  @doc "Every rule's id, in the order of the rule table."
  @spec rules() :: [atom()]
  def rules, do: Keyword.keys(@rules)

  @doc "The sentence stating the rule `finding` broke."
  @spec expected(map()) :: String.t()
  def expected(finding), do: elem(Keyword.fetch!(@rules, rule(finding)), 0)

  @doc "The one-line fix of `finding`; a missing input names the inputs that could stand for it."
  @spec fix(map()) :: String.t()
  def fix(%{"field" => field, "strays" => [_ | _] = strays} = finding) do
    if rule(finding) == :form_input,
      do:
        "rename the input #{Enum.join(strays, " or ")} to #{field}, or add an input named #{field}",
      else: generic(finding)
  end

  def fix(%{"field" => field} = finding) do
    if rule(finding) == :form_input, do: "add an input named #{field}", else: generic(finding)
  end

  def fix(finding), do: generic(finding)

  defp generic(finding), do: elem(Keyword.fetch!(@rules, rule(finding)), 1)

  @doc "The rule table of `usage-rules.md`: one row per rule with its sentence and fix."
  @spec table() :: String.t()
  def table do
    rows =
      Enum.map(@rules, fn {id, {expected, fix}} -> "| `#{id}` | #{expected} | #{fix} |\n" end)

    "| Rule | Expected | Fix |\n| --- | --- | --- |\n" <> Enum.join(rows)
  end

  @doc "The id of the rule `finding` broke."
  @spec rule(map()) :: atom()
  def rule(%{"check" => "navigation"}), do: :navigation
  def rule(%{"check" => "link"}), do: :link_answers
  def rule(%{"check" => "empty"}), do: :empty_page
  def rule(%{"check" => "not_covered"}), do: :labelled
  def rule(%{"check" => "not_probed"}), do: :not_probed
  def rule(%{"check" => "form", "field" => _field}), do: :form_input
  def rule(%{"check" => "toggle", "response" => "server error"}), do: :toggle_server_error
  def rule(%{"check" => "delete", "response" => "server error"}), do: :delete_server_error
  def rule(%{"response" => "server error"}), do: :submit_server_error
  def rule(%{"check" => "form"}), do: :form_served
  def rule(%{"check" => "toggle", "response" => "not saved"}), do: :toggle_saved
  def rule(%{"check" => "toggle", "response" => "gone on reload"}), do: :toggle_kept
  def rule(%{"check" => "toggle"}), do: :toggle_served
  def rule(%{"check" => "delete", "response" => "not deleted"}), do: :delete_removes
  def rule(%{"check" => "delete"}), do: :delete_served
  def rule(%{"check" => check, "read" => _read}) when check in @others, do: :read_scoped
  def rule(%{"check" => check, "response" => "unscoped"}) when check in @others, do: :row_owned
  def rule(%{"check" => check}) when check in @others, do: :row_guarded
  def rule(%{"check" => "role"}), do: :role_allowed
  def rule(%{"check" => "plan"}), do: :plan_granted
  def rule(%{"check" => "submit", "response" => response}), do: submitted(response)
  def rule(_finding), do: :fault

  defp submitted("framework text"), do: :framework_text
  defp submitted("refused"), do: :valid_saved
  defp submitted("saved, not shown"), do: :saved_shown
  defp submitted("saved"), do: :invalid_refused
  defp submitted("left the page"), do: :refused_stays
  defp submitted("silent"), do: :refused_says
  defp submitted("lost what was typed"), do: :refused_keeps
  defp submitted("saved ticked"), do: :unticked_false
  defp submitted("reload failed"), do: :reload_loads
  defp submitted("gone on reload"), do: :saved_kept
  defp submitted(_response), do: :submit_answers
end
