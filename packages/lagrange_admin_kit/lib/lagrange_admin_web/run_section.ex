defmodule LagrangeAdminWeb.RunSection do
  @moduledoc """
  A product's section of the run page (`admin-console/FR-059`). `load/2`
  reads what it draws for one run; `render/1` draws it from those assigns
  plus `:run`. A `:report` in the loaded map is the run's report, whose
  stages and walls the page's own panels draw.
  """
  @moduledoc tier: :extension

  require Logger

  @callback load(run :: struct(), actor :: term()) :: {:ok, map()} | :none
  @callback render(assigns :: map()) :: Phoenix.LiveView.Rendered.t()

  @type drawn :: %{
          name: atom(),
          report: map() | nil,
          html: Phoenix.HTML.safe() | false | nil,
          failed?: boolean()
        }

  @doc """
  Loads and draws a declared section for `run`, or `nil` when it answers
  `:none`. A section that raises in either is logged and comes back
  `failed?`, with no HTML and no report.
  """
  @spec draw(%{name: atom(), module: module()}, map(), term()) :: drawn() | nil
  def draw(%{name: name, module: module}, run, actor) do
    case module.load(run, actor) do
      {:ok, loaded} ->
        html =
          loaded
          |> Map.merge(%{run: run, __changed__: nil})
          |> module.render()
          |> Phoenix.HTML.Safe.to_iodata()
          |> IO.iodata_to_binary()
          |> String.trim()

        %{
          name: name,
          report: loaded[:report],
          html: html != "" && Phoenix.HTML.raw(html),
          failed?: false
        }

      :none ->
        nil
    end
  rescue
    error -> failed(name, run, Exception.format(:error, error, __STACKTRACE__))
  catch
    kind, reason -> failed(name, run, Exception.format(kind, reason, __STACKTRACE__))
  end

  defp failed(name, run, reason) do
    Logger.error("run page section #{name} failed for run #{run.id}: #{reason}")
    %{name: name, report: nil, html: nil, failed?: true}
  end
end
