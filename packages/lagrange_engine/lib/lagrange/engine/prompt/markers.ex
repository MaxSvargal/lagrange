defmodule Lagrange.Engine.Prompt.Markers do
  @moduledoc """
  The slots a role's message leaves for `Lagrange.Engine.Roles.PromptSections`
  to fill when the call launches: the task block, which a resumed session is
  told stands, and the runtime sections, which only the launch knows.

  Private-use code points, which no prompt text carries, so a marker cannot
  be confused with what a template or a person wrote. `fill/3` removes every
  one of them: nothing marked ever reaches a model.
  """
  @moduledoc tier: :internal

  @open ""
  @close ""

  @task_open @open <> "task" <> @close
  @task_close @open <> "/task" <> @close
  @runtime @open <> "runtime" <> @close

  @doc "`text` marked as the call's task block."
  @spec task(String.t()) :: String.t()
  def task(text), do: @task_open <> text <> @task_close

  @doc "Where the runtime sections go."
  @spec runtime() :: String.t()
  def runtime, do: @runtime

  @doc """
  The marked task block of `message`, or `nil` when it has none.
  """
  @spec task_of(String.t()) :: String.t() | nil
  def task_of(message) do
    case Regex.run(task_pattern(), message, capture: :all_but_first) do
      [task] -> task
      nil -> nil
    end
  end

  @doc """
  `message` with its task block replaced by `task` (a function of the block's
  text), its runtime marker by `runtime` (its trailing newlines trimmed),
  and every marker removed. A message with no runtime marker has `runtime`
  appended, where the sections always went before a template placed them.
  """
  @spec fill(String.t(), (String.t() -> String.t()), String.t()) :: String.t()
  def fill(message, task, runtime) when is_function(task, 1) and is_binary(runtime) do
    message = Regex.replace(task_pattern(), message, fn _whole, text -> task.(text) end)

    message =
      if String.contains?(message, @runtime),
        do: String.replace(message, @runtime, String.trim_trailing(runtime), global: false),
        else: message <> runtime

    strip(message)
  end

  @doc "`text` with every marker removed."
  @spec strip(String.t()) :: String.t()
  def strip(text) do
    text
    |> String.replace([@task_open, @task_close, @runtime], "")
  end

  defp task_pattern, do: ~r/#{@task_open}(.*?)#{@task_close}/su
end
