defmodule Lagrange.Engine.Attachments do
  @moduledoc """
  The files a model launch carries: its run's brief on a
  fresh session, and the person's sentences it delivers on any session, read
  from their messages (`attachments`, and the project's `context_attachments`)
  and put on the launch as `:reference_attachments`.
  """
  @moduledoc tier: :public

  @doc """
  Puts on `opts` the files of `message_ids`, the sentences this launch
  delivers, and of the run's brief unless the launch resumes a session that
  holds it.
  """
  @spec put(keyword(), map() | String.t() | nil, [String.t() | nil]) :: keyword()
  def put(opts, run, message_ids \\ []) do
    brief = if Keyword.get(opts, :resume_session_id), do: [], else: [brief_message_id(run)]

    case of_messages(brief ++ message_ids) do
      nil -> opts
      found -> Keyword.put(opts, :reference_attachments, found)
    end
  end

  @doc "The messages' tenant and their attachment summaries, or `nil` when they carry none."
  @spec of_messages([String.t() | nil]) :: {String.t(), [map()]} | nil
  def of_messages(message_ids) do
    message_ids
    |> Enum.filter(&is_binary/1)
    |> Enum.uniq()
    |> Enum.flat_map(&message_attachments/1)
    |> case do
      [] ->
        nil

      [{tenant_id, _} | _] = found ->
        {tenant_id, found |> Enum.flat_map(&elem(&1, 1)) |> Enum.uniq_by(& &1["id"])}
    end
  end

  defp message_attachments(message_id) do
    case Lagrange.Engine.get_message(message_id, authorize?: false, not_found_error?: false) do
      {:ok, %{tenant_id: tenant_id, options: %{} = options}} ->
        case List.wrap(options["attachments"]) ++ List.wrap(options["context_attachments"]) do
          [] -> []
          attachments -> [{tenant_id, attachments}]
        end

      _none ->
        []
    end
  end

  defp brief_message_id(run_id) when is_binary(run_id) do
    case Lagrange.Engine.get_run(run_id, authorize?: false, not_found_error?: false) do
      {:ok, %{} = run} -> brief_message_id(run)
      _ -> nil
    end
  end

  defp brief_message_id(%{message_id: message_id}), do: message_id
  defp brief_message_id(_run), do: nil
end
