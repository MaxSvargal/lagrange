defmodule Gatehouse.OpenSpec.AshVerify.Solo do
  @moduledoc """
  The protocol of a product's solo task, the one `ash_verify: [solo_task:]`
  names (`verification/FR-1080`):

      mix <solo_task> <app_dir> <report_dir> <file>=<id>...

  Pair `n` (from 0) runs as its own `mix test <file> --only scenario:<id>`
  in `<app_dir>` and leaves `<report_dir>/<n>.tsv` and its exit status in
  `<report_dir>/<n>.status`. A product's task starts what the children
  share, calls `run/3` with the environment that reaches them, and stops it.
  """
  @moduledoc tier: :public

  @formatter "LagrangeTestKit.ScenarioReport"

  @doc "The test formatter every scenario run reports through."
  @spec formatter() :: String.t()
  def formatter, do: @formatter

  @doc "The `<file>=<id>` argument of a pair."
  @spec arg({String.t(), String.t()}) :: String.t()
  def arg({file, id}), do: "#{file}=#{id}"

  @doc "`{app_dir, report_dir, pairs}` from the task's arguments, each pair split at its last `=`."
  @spec parse([String.t()]) ::
          {:ok, {String.t(), String.t(), [{String.t(), String.t()}]}} | {:error, String.t()}
  def parse([app_dir, report_dir | args]) when args != [] do
    pairs = Enum.map(args, &Regex.run(~r/\A(.+)=([^=]+)\z/, &1))

    case Enum.find_index(pairs, &is_nil/1) do
      nil -> {:ok, {app_dir, report_dir, for([_, file, id] <- pairs, do: {file, id})}}
      n -> {:error, "not a <file>=<id> pair: #{Enum.at(args, n)}"}
    end
  end

  def parse(_args), do: {:error, "usage: <app_dir> <report_dir> <file>=<id>..."}

  @doc "One `{args, env, n}` per pair: the child's `mix` arguments, its environment and its index."
  @spec children([{String.t(), String.t()}], Path.t(), [{String.t(), String.t()}]) ::
          [{[String.t()], [{String.t(), String.t()}], non_neg_integer()}]
  def children(server_env, report_dir, pairs) do
    for {{file, id}, n} <- Enum.with_index(pairs) do
      env =
        server_env ++ [{"MIX_ENV", "test"}, {"LOOP_REPORT", Path.join(report_dir, "#{n}.tsv")}]

      {["test", file, "--formatter", @formatter, "--only", "scenario:#{id}"], env, n}
    end
  end

  @doc """
  Runs each child of `argv` in turn in its app directory with `server_env`
  and writes its status. `runner` stands in for `System.cmd("mix", ...)`.
  """
  @spec run([String.t()], [{String.t(), String.t()}], (list(), keyword() -> {term(), integer()})) ::
          :ok | {:error, String.t()}
  def run(argv, server_env, runner \\ &System.cmd("mix", &1, &2)) do
    with {:ok, {app_dir, report_dir, pairs}} <- parse(argv) do
      File.mkdir_p!(report_dir)

      for {args, env, n} <- children(server_env, report_dir, pairs) do
        {_output, status} = runner.(args, cd: app_dir, env: env, stderr_to_stdout: true)
        File.write!(Path.join(report_dir, "#{n}.status"), to_string(status))
      end

      :ok
    end
  end
end
