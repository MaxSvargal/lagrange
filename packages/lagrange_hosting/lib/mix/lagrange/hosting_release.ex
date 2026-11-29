defmodule Lagrange.Hosting.Release do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The `mix release` step a product that runs BEAM sandboxes takes from
  hosting (`hosting/FR-009`): `bin/start.boot`, which starts only `kernel`
  and `stdlib` from the release's own `lib/`.

      releases: [shop: [steps: [:assemble, &Lagrange.Hosting.Release.sandbox_boot/1]]]
  """
  @moduledoc tier: :public

  @doc "Writes `bin/start.boot` and removes the `.script` and `.rel` it was made from."
  @spec sandbox_boot(Mix.Release.t()) :: Mix.Release.t()
  def sandbox_boot(release) do
    base = Path.join([release.path, "bin", "start"])

    :ok = Mix.Release.make_boot_script(release, base, kernel: :permanent, stdlib: :permanent)

    {:ok, [{:script, id, instructions}]} = :file.consult(~c"#{base}.script")

    instructions =
      Enum.map(instructions, fn
        {:path, paths} -> {:path, Enum.map(paths, &root_relative/1)}
        other -> other
      end)

    File.write!(base <> ".boot", :erlang.term_to_binary({:script, id, instructions}))
    File.rm!(base <> ".script")
    File.rm!(base <> ".rel")
    release
  end

  defp root_relative(path) do
    path |> to_string() |> String.replace_prefix("$RELEASE_LIB/", "$ROOT/lib/") |> to_charlist()
  end
end
