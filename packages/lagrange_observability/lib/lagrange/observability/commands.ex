defmodule Lagrange.Observability.Commands do
  @moduledoc """
  The operator command converge runs (`observability/FR-024`):
  `observe.converge DIR HOSTS` enrolls the inventory's hosts and revokes the
  ones gone, writing each new token to `DIR/<name>.token` (mode 0600) and
  printing only names. `observe.merge FROM TO` merges source `FROM` into
  `TO` (`observability/FR-029`).
  """
  @moduledoc tier: :internal

  @doc "Converges the sources to `hosts`, `name:kind:owner` entries joined by commas."
  @spec converge(String.t(), String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def converge(dir, hosts) do
    with {:ok, parsed} <- parse(hosts) do
      result = Lagrange.Observability.converge_sources(parsed)
      File.mkdir_p!(dir)

      for {name, token} <- result.enrolled do
        path = Path.join(dir, name <> ".token")
        File.write!(path, token)
        File.chmod!(path, 0o600)
      end

      {:ok,
       "observe -- enrolled #{names(Enum.map(result.enrolled, &elem(&1, 0)))}; " <>
         "kept #{names(result.kept)}; revoked #{names(result.revoked)}"}
    end
  end

  @doc "Merges the source named `from` into the one named `to`; a second run answers ok."
  @spec merge(String.t(), String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def merge(from, to) do
    case Lagrange.Observability.merge_source(from, to) do
      {:ok, %{moved: moved, skipped: skipped}} ->
        {:ok, "observe -- merged #{from} into #{to}: moved #{moved}, already held #{skipped}"}

      {:error, message} ->
        {:error, "observe -- #{message}"}
    end
  end

  @kinds Map.new(~w(server workstation loop_host orchestrator)a, &{Atom.to_string(&1), &1})

  defp parse(hosts) do
    hosts
    |> String.split(",", trim: true)
    |> Enum.reduce_while({:ok, []}, fn entry, {:ok, acc} ->
      case String.split(String.trim(entry), ":") do
        [name, kind, owner] when is_map_key(@kinds, kind) and name != "" and owner != "" ->
          {:cont, {:ok, [%{name: name, kind: @kinds[kind], owner: owner} | acc]}}

        _ ->
          {:halt, {:error, "observe -- #{inspect(entry)} is not name:kind:owner"}}
      end
    end)
    |> case do
      {:ok, parsed} -> {:ok, Enum.reverse(parsed)}
      error -> error
    end
  end

  defp names([]), do: "none"
  defp names(names), do: Enum.join(names, ", ")
end
