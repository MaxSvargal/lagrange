defmodule MyApp.Accounts.Refusal do
  @moduledoc "An operation the subscriber's plan does not allow, and where to change that."

  use Splode.Error, fields: [:explain, :link], class: :forbidden

  def message(%{explain: explain}), do: explain

  @doc "The refusal `error` carries, or nil."
  def find(%__MODULE__{} = refusal), do: refusal
  def find(%{errors: errors}) when is_list(errors), do: Enum.find_value(errors, &find/1)
  def find(_error), do: nil
end
