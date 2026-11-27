defmodule Lagrange.Hosting.GatewayPlan do
  @moduledoc """
  Which gateway release a release locks, the wire versions each speaks, and what the
  before_cutover step does about the running one (`deployment/FR-222`, `deployment/FR-342`).

      elixir gateway-plan.exs id CHECKOUT
      elixir gateway-plan.exs target RELEASE
      elixir gateway-plan.exs wire DIR
      elixir gateway-plan.exs compatible CLIENT_DIR GATEWAY_DIR
      elixir gateway-plan.exs plan RELEASE GATEWAY_ROOT

  `plan` prints `keep MESSAGE`, `switch ID MESSAGE` or `refuse MESSAGE` and exits 0, 0 and 1.
  """

  @id_file "GATEWAY_ID"
  @wire_file "GATEWAY_WIRE"

  @doc "`VERSION-REF12` of the ex_sandbox CHECKOUT's `mix.lock` and deps lock."
  @spec id(Path.t()) :: {:ok, String.t()} | :error
  def id(checkout) do
    with {:ok, mix} <- File.read(Path.join(checkout, "deps/ex_sandbox/mix.exs")),
         [_, version] <- Regex.run(~r/^\s*@version "([^"]+)"/m, mix),
         {:ok, lock} <- File.read(Path.join(checkout, "mix.lock")),
         [_, ref] <- Regex.run(~r/^\s*"ex_sandbox": \{:git, "[^"]*", "([0-9a-f]{12})/m, lock) do
      {:ok, "#{version}-#{ref}"}
    else
      _ -> :error
    end
  end

  @doc "The gateway release RELEASE recorded at its build."
  @spec target(Path.t()) :: {:ok, String.t()} | :error
  def target(release) do
    case File.read(Path.join(release, @id_file)) do
      {:ok, recorded} -> if (id = String.trim(recorded)) != "", do: {:ok, id}, else: :error
      _ -> :error
    end
  end

  @doc "The wire versions DIR records; a directory built before the record spoke 2 and 1."
  @spec wire(Path.t()) :: [String.t()]
  def wire(dir) do
    case File.read(Path.join(dir, @wire_file)) do
      {:ok, text} when text != "" -> text |> String.split("\n") |> hd() |> String.split()
      _ -> ~w(2 1)
    end
  end

  @spec compatible(Path.t(), Path.t()) :: :ok | {:error, String.t()}
  def compatible(client, gateway) do
    {client, versions} = {wire(client), wire(gateway)}

    cond do
      not File.dir?(gateway) ->
        {:error, "speaks gateway wire #{Enum.join(client, " ")} and no gateway is at #{gateway}"}

      Enum.any?(client, &(&1 in versions)) ->
        :ok

      true ->
        {:error,
         "speaks gateway wire #{Enum.join(client, " ")} and the gateway speaks #{Enum.join(versions, " ")}"}
    end
  end

  @spec plan(Path.t(), Path.t()) ::
          {:keep, String.t()} | {:switch, String.t(), String.t()} | {:refuse, String.t()}
  def plan(release, root) do
    name = Path.basename(release)
    running = running(root)

    case target(release) do
      {:ok, ^running} ->
        {:keep, "#{name} locks #{running}, the gateway it runs; nothing is restarted"}

      {:ok, locked} ->
        gateway = Path.join(root, locked)

        with true <- File.exists?(Path.join(gateway, "bin/ex_sandbox_gateway")),
             :ok <- compatible(release, gateway) do
          {:switch, locked, "#{name} locks #{locked} and #{runs(running)}"}
        else
          false -> unswitchable(release, root, running, "gateway release #{locked} is not built")
          {:error, why} -> {:refuse, "#{name} #{why} (#{locked}); nothing is switched"}
        end

      :error ->
        unswitchable(release, root, running, "#{name} names no gateway release")
    end
  end

  defp runs(nil), do: "no gateway runs (no current link)"
  defp runs(running), do: "the gateway runs #{running}"

  defp unswitchable(_release, _root, nil, reason),
    do: {:refuse, "#{reason}, and no gateway runs (no current link) to keep; nothing is switched"}

  defp unswitchable(release, root, running, reason) do
    case compatible(release, Path.join(root, running)) do
      :ok ->
        {:keep,
         "#{reason}; the running gateway #{running} speaks its wire, so nothing is restarted"}

      {:error, why} ->
        {:refuse,
         "#{reason}, and #{Path.basename(release)} #{why} (#{running}); nothing is switched"}
    end
  end

  defp running(root) do
    case File.read_link(Path.join(root, "current")) do
      {:ok, link} -> Path.basename(link)
      {:error, _} -> nil
    end
  end

  @doc false
  def main(["id", checkout]), do: print(id(checkout))
  def main(["target", release]), do: print(target(release))
  def main(["wire", dir]), do: IO.puts(Enum.join(wire(dir), " "))

  def main(["compatible", client, gateway]) do
    with {:error, why} <- compatible(client, gateway), do: halt(why)
  end

  def main(["plan", release, root]) do
    case plan(release, root) do
      {:keep, message} -> IO.puts("keep " <> message)
      {:switch, id, message} -> IO.puts("switch #{id} " <> message)
      {:refuse, message} -> halt("refuse " <> message)
    end
  end

  def main(argv), do: halt("gateway-plan: unknown arguments #{inspect(argv)}", 2)

  defp print({:ok, value}), do: IO.puts(value)
  defp print(:error), do: System.halt(1)

  defp halt(message, code \\ 1) do
    IO.puts(message)
    System.halt(code)
  end
end

Lagrange.Hosting.GatewayPlan.main(System.argv())
