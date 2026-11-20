defmodule LagrangeTestKit.ScenarioReportEnvTest do
  @moduledoc "`verification/FR-1080`: where the scenario report is written, by option or by `LOOP_REPORT`."
  use ExUnit.Case, async: true

  # guards: LagrangeTestKit.ScenarioReport.init/1, the report path is the option's, else LOOP_REPORT's, else none

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias LagrangeTestKit.ScenarioReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp opened(opts) do
    case ScenarioReport.init(opts) do
      {:ok, :disabled} ->
        :disabled

      {:ok, %{device: device}} ->
        :ok = File.close(device)
        :opened
    end
  end

  test "the loop_report option is the path, over LOOP_REPORT", %{tmp_dir: tmp} do
    with_env(LOOP_REPORT: Path.join(tmp, "variable/report.tsv"))

    assert opened(loop_report: Path.join(tmp, "option/report.tsv")) == :opened
    assert File.exists?(Path.join(tmp, "option/report.tsv"))
    refute File.exists?(Path.join(tmp, "variable"))
  end

  test "with no option, LOOP_REPORT is the path", %{tmp_dir: tmp} do
    with_env(LOOP_REPORT: Path.join(tmp, "variable/report.tsv"))

    assert opened([]) == :opened
    assert File.exists?(Path.join(tmp, "variable/report.tsv"))
  end

  test "with neither, or an empty LOOP_REPORT, nothing is recorded" do
    with_env(LOOP_REPORT: nil)
    assert opened([]) == :disabled

    with_env(LOOP_REPORT: "")
    assert opened([]) == :disabled
  end
end
