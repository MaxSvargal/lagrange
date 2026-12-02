defmodule Lagrange.Engine.McpServer do
  @moduledoc """
  A product's own MCP server, which a stage declares under
  `tools: [servers: [...]]` (`model-access/FR-073`): its name in the
  model's MCP config, and how the platform starts it, confined, over stdio
  (`model-access/FR-074`).

  `spec/1` is handed the invocation's context (`:run_id`, `:stage_id`,
  `:workspace`, `:storage_path`) and answers:

    * `:command`, `:args` -- the program and its arguments.
    * `:env` -- the only variables the server's process holds.
    * `:read`, `:write` -- the only paths it reads, and reads and writes.
    * `:network` -- `:none`, or `{:loopback, port}` for one local port.
    * `:timeout` -- milliseconds one tool call may take.
    * `:limits` -- `:stderr_bytes`, the bound on the stderr kept.
  """
  @moduledoc tier: :extension

  @type network :: :none | {:loopback, :inet.port_number()}
  @type spec :: %{
          required(:command) => String.t(),
          optional(:args) => [String.t()],
          optional(:env) => [{String.t(), String.t()}],
          optional(:read) => [Path.t()],
          optional(:write) => [Path.t()],
          optional(:network) => network(),
          optional(:timeout) => pos_integer(),
          optional(:limits) => map()
        }

  @callback name() :: String.t()
  @callback spec(context :: map()) :: spec()

  @doc """
  The role option's build-time check: every entry a module implementing this
  behaviour, every name unique on the stage and apart from the platform's
  own server.
  """
  @spec validate(term()) :: {:ok, [module()]} | {:error, String.t()}
  def validate(modules) when is_list(modules) do
    with :ok <- implemented(modules), :ok <- distinct(modules), do: {:ok, modules}
  end

  def validate(other), do: {:error, "`servers:` takes a list of modules, got #{inspect(other)}"}

  defp implemented(modules) do
    case Enum.reject(modules, &server?/1) do
      [] ->
        :ok

      [module | _] ->
        {:error, "#{inspect(module)} does not implement #{inspect(__MODULE__)} (name/0, spec/1)"}
    end
  end

  defp server?(module) when is_atom(module) do
    match?({:module, _}, Code.ensure_compiled(module)) and
      function_exported?(module, :name, 0) and function_exported?(module, :spec, 1)
  end

  defp server?(_other), do: false

  defp distinct(modules) do
    platform = platform_name()

    collision =
      Enum.find_value(modules, fn module ->
        name = module.name()

        cond do
          name == platform ->
            "#{inspect(module)} answers #{inspect(name)}, the platform's own server"

          other = Enum.find(modules, &(&1 != module and &1.name() == name)) ->
            "#{inspect(module)} and #{inspect(other)} both answer #{inspect(name)}"

          true ->
            nil
        end
      end)

    if collision, do: {:error, collision}, else: :ok
  end

  defp platform_name do
    Lagrange.Config.product_slug()
  rescue
    _unconfigured -> nil
  end
end
