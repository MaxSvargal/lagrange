defmodule Lagrange.Hosting.Slots do
  @moduledoc """
  The two places a published application runs from inside one sandbox.

  Two slots let a candidate build and start beside the version that serves; the
  switch is one file write plus one route.

  | slot    | directory in the sandbox | port  |
  |---------|--------------------------|-------|
  | `:root` | `/workspace`             | P     |
  | `"a"`   | `/workspace/.slots/a`    | P     |
  | `"b"`   | `/workspace/.slots/b`    | P + 1 |

  `:root` means the application runs from the workspace itself, with no
  slot. A sandbox whose root serves is adopted into `"b"` by its first
  publish. P is the sandbox's `service_port`.

  The serving slot is the file `.slots/serving` under the workspace, written by
  the platform on the host. No file means the root serves. While `.slots/standing`
  names a commit, slot `"a"` runs that commit for the root (`sandbox/FR-1593`).
  """
  @moduledoc tier: :public

  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Workspace.Session

  @type slot :: String.t()
  @type serving :: slot() | :root

  @workspace "/workspace"
  @serving_file ".slots/serving"
  @standing_file ".slots/standing"

  @doc "Where `slot` runs from, as the sandbox sees it."
  @spec dir(serving()) :: String.t()
  def dir(:root), do: @workspace
  def dir(slot) when slot in ["a", "b"], do: Path.join([@workspace, ".slots", slot])

  @doc "The port `slot` listens on, for a sandbox whose service port is `base`."
  @spec port(serving(), pos_integer()) :: pos_integer()
  def port(:root, base), do: base
  def port("a", base), do: base
  def port("b", base), do: base + 1

  @doc """
  The slot a candidate builds and starts in, given the one that serves.

  The root and `"a"` share port P, so a candidate beside either of them goes
  to `"b"`.
  """
  @spec free(serving()) :: slot()
  def free(:root), do: "b"
  def free("a"), do: "b"
  def free("b"), do: "a"

  @doc "The slot serving the workspace at host path `root`."
  @spec serving(String.t()) :: serving()
  def serving(root) do
    case Backend.read(Path.join(root, @serving_file)) do
      {:ok, contents} -> parse(String.trim(contents))
      {:error, _} -> :root
    end
  end

  defp parse(slot) when slot in ["a", "b"], do: slot
  defp parse(_), do: :root

  @doc """
  Records `slot` as the one serving the workspace at host path `root`.

  A rename, so a reader sees the old slot or the new one and never an empty
  file.
  """
  @spec serve(String.t(), slot()) :: :ok | {:error, term()}
  def serve(root, slot) when slot in ["a", "b"], do: put(root, @serving_file, slot)

  @doc "The commit slot `\"a\"` runs for the root of the workspace at host path `root`, or `nil`."
  @spec standing(String.t()) :: String.t() | nil
  def standing(root) do
    case Backend.read(Path.join(root, @standing_file)) do
      {:ok, sha} -> sha
      {:error, _} -> nil
    end
  end

  @doc "Records commit `sha` as the one that stands in for the root."
  @spec stand(String.t(), String.t()) :: :ok | {:error, term()}
  def stand(root, sha), do: put(root, @standing_file, sha)

  @doc "Removes the record `stand/2` wrote, if there is one."
  @spec unstand(String.t()) :: :ok | {:error, term()}
  def unstand(root) do
    case Backend.rm(Path.join(root, @standing_file)) do
      {:error, :enoent} -> :ok
      result -> result
    end
  end

  defp put(root, file, contents) do
    path = Path.join(root, file)
    partial = path <> ".partial"

    with :ok <- Backend.mkdir_p(Path.dirname(path)),
         :ok <- Backend.write(partial, contents, mode: 0o600) do
      Backend.rename(partial, path)
    end
  end

  @doc """
  The ports a sandbox publishes besides `service_port`: P + 1 for slot `b`,
  and none for a sandbox that serves nothing.
  """
  @spec extra_ports(pos_integer() | nil) :: [pos_integer()]
  def extra_ports(nil), do: []
  def extra_ports(base), do: [port("b", base)]

  @doc """
  `record` as the mechanism sees it, asking for both slots' ports.

  The `to_sandbox/2` that `AshSandbox.RegistryTemplate` generates does not carry the second port,
  and the record stores only P, so the second is derived here rather than
  stored.
  """
  @spec sandbox(struct()) :: ExSandbox.Sandbox.t()
  def sandbox(record) do
    sandbox = Lagrange.Hosting.SandboxRecord.to_sandbox(record)
    %{sandbox | extra_service_ports: extra_ports(sandbox.service_port)}
  end

  @doc "Puts commit `sha` in `slot`, through the workspace's session."
  @spec checkout(String.t(), slot(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def checkout(root, slot, sha), do: Session.checkout_slot(root, slot, sha)
end
