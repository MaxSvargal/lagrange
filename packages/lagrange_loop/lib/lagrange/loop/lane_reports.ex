defmodule Lagrange.Loop.LaneReports do
  @moduledoc """
  What the lane reports of the host say (`lane_reports` of
  `Lagrange.Loop.HostProfile`): `NAME.report` of the branch `lane/NAME` ends each
  pass of the lane with one marker line. A `NAME-READY SHA` hands back while the
  lane works on; `NAME-DONE SHA`, `NAME-FAILED REASON` and the steward's own
  endings finish it, and `NAME-RELAUNCHED` starts it again.
  """
  @moduledoc tier: :internal

  @markers ~w(READY DONE FAILED RELAUNCHED LANDED LAND-REFUSED FAILED-SEEN)

  @doc "Whether `branch`'s report hands work back: a `READY` or `DONE` line stands in it (`coding-loop/FR-10012`)."
  @spec handed_back?(Path.t(), String.t()) :: boolean()
  def handed_back?(dir, branch), do: Enum.any?(markers(dir, branch), &(&1 in ~w(READY DONE)))

  @doc "Whether `branch`'s lane has ended: its report's last marker is an ending (`coding-loop/FR-611`)."
  @spec finished?(Path.t() | nil, String.t()) :: boolean()
  def finished?(nil, _branch), do: false
  def finished?(dir, branch), do: last(dir, branch) not in [nil, "READY", "RELAUNCHED"]

  @doc "The last marker of `branch`'s report, nil for none."
  @spec last(Path.t(), String.t()) :: String.t() | nil
  def last(dir, branch), do: List.last(markers(dir, branch))

  @doc """
  The hand-backs of the reports in `dir`, newest report first, as `{name, sha}`:
  the commit of the last `READY` or `DONE` line that no `LANDED` line follows;
  with them how many reports do not read (`coding-loop/FR-12412`).
  """
  @spec hand_backs(Path.t()) ::
          {:ok, [{String.t(), String.t()}], non_neg_integer()} | {:error, File.posix()}
  def hand_backs(dir) do
    with {:ok, files} <- File.ls(dir) do
      read =
        for file <- files, Path.extname(file) == ".report" do
          path = Path.join(dir, file)

          with {:ok, text} <- File.read(path),
               {:ok, %{mtime: mtime}} <- File.stat(path, time: :posix) do
            name = Path.rootname(file)
            {mtime, name, hand_back(name, text)}
          end
        end

      {unread, read} = Enum.split_with(read, &match?({:error, _}, &1))
      rows = for {_at, name, sha} <- Enum.sort(read, :desc), sha != nil, do: {name, sha}
      {:ok, rows, length(unread)}
    end
  end

  defp hand_back(name, text) do
    ~r/^#{Regex.escape(name)}-(?:(?:READY|DONE)[ \t]+([0-9a-f]{7,40})|LANDED)\b/m
    |> Regex.scan(text, capture: :all_but_first)
    |> List.last([])
    |> List.first()
  end

  defp markers(dir, "lane/" <> name) do
    with false <- String.contains?(name, "/"),
         {:ok, text} <- File.read(Path.join(dir, name <> ".report")) do
      ~r/^#{Regex.escape(name)}-(#{Enum.join(@markers, "|")})\b(?!-)/m
      |> Regex.scan(text, capture: :all_but_first)
      |> List.flatten()
    else
      _ -> []
    end
  end

  defp markers(_dir, _branch), do: []
end
