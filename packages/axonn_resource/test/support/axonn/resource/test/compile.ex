defmodule Axonn.Resource.Test.Compile do
  @moduledoc """
  Compiles a resource source at runtime and returns what its verifiers said:
  `{:ok, module}` or `{:error, exception}`. Spark runs verifiers in
  `@after_verify`, in the compiler's checker process, so the caller runs them
  itself with `{Spark.Dsl, :test_collector}` set, and the checker's own run
  reports to a process that discards it.
  """

  @spec compile(String.t(), module()) :: {:ok, module()} | {:error, Exception.t()}
  def compile(source, module) do
    Process.put({Spark.Dsl, :test_collector}, self())

    source =
      String.replace(
        source,
        ~r/\A(\s*defmodule [^\n]+ do\n)/,
        "\\1@after_verify #{inspect(__MODULE__)}\n"
      )

    {result, _diagnostics} =
      Code.with_diagnostics(fn ->
        try do
          Code.compile_string(source)
          module.__verify_spark_dsl__(module)
          :compiled
        rescue
          exception -> {:raised, exception}
        end
      end)

    case result do
      {:raised, exception} -> {:error, exception}
      :compiled -> verdict(module)
    end
  after
    Process.delete({Spark.Dsl, :test_collector})
  end

  @doc false
  def __after_verify__(_module) do
    Process.put({Spark.Dsl, :test_collector}, spawn(fn -> :ok end))
    :ok
  end

  @doc "A module name under `parent` no other call returns."
  def unique(parent), do: Module.concat(parent, "Fixture#{System.unique_integer([:positive])}")

  defp verdict(module) do
    receive do
      {Spark.Dsl, :verifier_warnings, ^module, _warnings} -> verdict(module)
      {Spark.Dsl, :verifier_errors, ^module, [error | _]} -> {:error, error}
      {Spark.Dsl, :verifier_errors, ^module, []} -> {:ok, module}
    after
      0 -> {:ok, module}
    end
  end
end
