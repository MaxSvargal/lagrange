defmodule Lagrange.Resource.Actions.Prune do
  @moduledoc """
  A generic action that runs the resource's `:prune` destroy over every row
  it matches, as one atomic statement in every tenant. An AshOban scheduled
  action runs it, since a schedule cannot run a destroy itself.

  Options:

    * `:arguments` - an `{module, function, args}` returning the arguments
      for `:prune`, called once per run, so a count and the destroy share
      one cutoff.
    * `:count` - a read action taking the same arguments; the rows it
      matches are counted before the destroy.
    * `:telemetry` - an event emitted after the destroy with the count as
      the `count` measurement and the arguments as metadata. Needs `:count`.
  """
  use Ash.Resource.Actions.Implementation

  require Logger

  @impl true
  def run(input, opts, _context) do
    resource = input.resource
    arguments = arguments(opts[:arguments])
    count = count(resource, opts[:count], arguments)

    case Ash.bulk_destroy(resource, :prune, arguments,
           authorize?: false,
           strategy: [:atomic],
           return_errors?: true
         ) do
      %Ash.BulkResult{status: :success} ->
        if event = opts[:telemetry], do: :telemetry.execute(event, %{count: count}, arguments)
        :ok

      %Ash.BulkResult{errors: errors} ->
        Logger.warning("#{inspect(resource)}: expired rows not removed: #{inspect(errors)}")
        :ok
    end
  end

  defp arguments(nil), do: %{}
  defp arguments({module, function, args}), do: apply(module, function, args)

  defp count(_resource, nil, _arguments), do: nil

  defp count(resource, read, arguments) do
    resource
    |> Ash.Query.for_read(read, arguments, authorize?: false)
    |> Ash.count!(authorize?: false)
  end
end
