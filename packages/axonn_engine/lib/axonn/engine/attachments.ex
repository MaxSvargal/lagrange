defmodule Axonn.Engine.Attachments do
  @moduledoc """
  The files a run's brief carried (`studio/FR-028`), read from the message the
  run answers and put on a fresh model launch as `:reference_attachments`.
  """

  @doc "Puts the run's attachments on `opts`, unless the launch resumes a session that holds them."
  @spec put(keyword(), map() | String.t() | nil) :: keyword()
  def put(opts, run) do
    with nil <- Keyword.get(opts, :resume_session_id),
         {_tenant_id, _attachments} = found <- of_run(run) do
      Keyword.put(opts, :reference_attachments, found)
    else
      _resumed_or_none -> opts
    end
  end

  @doc "The run's tenant and its message's attachment summaries, or `nil` when it has none."
  @spec of_run(map() | String.t() | nil) :: {String.t(), [map()]} | nil
  def of_run(run_id) when is_binary(run_id) do
    case Axonn.Engine.get_run(run_id, authorize?: false, not_found_error?: false) do
      {:ok, %{} = run} -> of_run(run)
      _ -> nil
    end
  end

  def of_run(%{message_id: message_id, tenant_id: tenant_id}) when is_binary(message_id) do
    case Axonn.Engine.get_message(message_id, authorize?: false, not_found_error?: false) do
      {:ok, %{options: %{"attachments" => [_ | _] = attachments}}} -> {tenant_id, attachments}
      _ -> nil
    end
  end

  def of_run(_run), do: nil
end
