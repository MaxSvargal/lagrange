defmodule LagrangeApp.Probe.Rule do
  @moduledoc """
  The rule a probe finding broke, in one sentence.
  """
  @moduledoc tier: :internal

  @others ~w(other_visitor other_account other_organization)

  @doc "The sentence stating the rule `finding` broke."
  def expected(%{"check" => "navigation"}),
    do: "every page of the set must be linked from every page's navigation, starting at /"

  def expected(%{"check" => "link"}), do: "every link on a page must open a page that answers"

  def expected(%{"check" => "empty"}),
    do: "a page must render without error text when nothing has been saved yet"

  def expected(%{"check" => "not_covered"}),
    do: "every control of a form must have a label a person can read"

  def expected(%{"check" => "not_probed"}),
    do: "a relation is probed only with another owner's row the person may not read"

  def expected(%{"check" => "form", "field" => _field}),
    do: "a create form must render a control for every required input"

  def expected(%{"check" => check, "response" => "server error"}),
    do: "#{action(check)} must answer without a server error"

  def expected(%{"check" => "form"}),
    do: "every operation must have its form on a page the router serves"

  def expected(%{"check" => "toggle", "response" => "not saved"}),
    do: "a click on a toggle must save the flipped value"

  def expected(%{"check" => "toggle", "response" => "gone on reload"}),
    do: "a toggled value must still be set after a reload"

  def expected(%{"check" => "toggle"}),
    do: "every toggle operation must have its control on a page the router serves"

  def expected(%{"check" => "delete", "response" => "not deleted"}),
    do: "a click on delete must remove the row"

  def expected(%{"check" => "delete"}),
    do: "every delete operation must have its form or button on a page the router serves"

  def expected(%{"check" => check, "read" => _read}) when check in @others,
    do: "a read must return only the rows of the person or organization asking"

  def expected(%{"check" => check, "response" => "unscoped"}) when check in @others,
    do: "every row must belong to someone, so no one can change another's rows"

  def expected(%{"check" => check}) when check in @others,
    do: "no one may change or delete a row that belongs to someone else"

  def expected(%{"check" => "role"}),
    do: "a person must not run an operation their role does not allow"

  def expected(%{"check" => "plan"}),
    do: "an operation must not run on a plan that does not grant it"

  def expected(%{"check" => "submit", "response" => response}), do: submitted(response)
  def expected(_finding), do: "the application must answer what the probe did without a fault"

  defp submitted("framework text"), do: "a page must never show a framework's error text"
  defp submitted("refused"), do: "a form filled in correctly must be saved"

  defp submitted("saved, not shown"),
    do: "after a form is saved, the page must show what was saved"

  defp submitted("saved"),
    do: "a form with a blank required input or a value that does not fit must be refused"

  defp submitted("left the page"), do: "a refused form must stay on its page"
  defp submitted("silent"), do: "a refused form must say on the page why it was refused"

  defp submitted("lost what was typed"),
    do: "a refused form must keep what the person typed in its other inputs"

  defp submitted("saved ticked"), do: "a checkbox left unticked must be saved as false"
  defp submitted("reload failed"), do: "the page a form lands on must load again on a reload"
  defp submitted("gone on reload"), do: "what a form saved must still be shown after a reload"
  defp submitted(_response), do: "a form must answer what was submitted without a fault"

  defp action("toggle"), do: "a click on a toggle"
  defp action("delete"), do: "a click on delete"
  defp action(_submit), do: "a submitted form"
end
