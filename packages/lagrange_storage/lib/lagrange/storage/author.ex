defmodule Lagrange.Storage.Author do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Who a workspace commit is by, in the form the history attributes.

  Every commit carries an author line for a person running `git log` and an
  origin trailer named after the product (`Lagrange-Origin` when no product is
  declared), which `studio/FR-064` reads:

      Author: Build <coder@agents.tasks.local>

          Save lib/app_web/live/page.ex

          Lagrange-Origin: agent
          Lagrange-Run: 018f...

  ⚠️ **Never parse the email.** It changes when a role is renamed; read the
  `Lagrange-Origin` trailer:
  `git log --format=%(trailers:key=Lagrange-Origin,valueonly)`.

  The display name follows the role's label; the email is built from the role's
  value. Every commit goes through `Lagrange.Storage.Repository.commit/3`, which
  sets the trailer from the author it was handed. Identity is passed as `-c` on
  each `git` call, never written into a repository config.
  """
  @moduledoc tier: :public

  @typedoc """
  Who made a change, as `studio/FR-064` distinguishes them: an agent acting in
  a run, a person at the keyboard, or the platform materializing a design.
  """
  @type origin :: :agent | :person | :platform

  @type t :: %__MODULE__{
          name: String.t(),
          email: String.t(),
          origin: origin(),
          run_id: String.t() | nil
        }

  @enforce_keys [:name, :email, :origin]
  defstruct [:name, :email, :origin, :run_id]

  @doc """
  The platform, committing on nobody's behalf -- the baseline
  `Repository.ensure/1` writes, and the generated side of a materialization.
  """
  @spec platform() :: t()
  def platform,
    do: %__MODULE__{
      name: Lagrange.Platform.Config.product_name(),
      email: "platform@#{Lagrange.Config.product_slug()}.local",
      origin: :platform
    }

  @doc """
  A person, by the identity they are known by in the product.
  """
  @spec person(String.t(), String.t()) :: t()
  def person(name, email) when is_binary(name) and is_binary(email) do
    %__MODULE__{name: name, email: email, origin: :person}
  end

  @doc """
  An agent in the role named `role`, acting in run `run_id`. `name` is the
  words a person reads for the role; it defaults to the role's name.

  The run is not optional. An agent commit whose run cannot be named is one
  `studio/FR-064` can attribute to a role and to nothing else, and *which run
  wrote this* is the question a person asks the moment two runs have touched
  one file.
  """
  @spec agent(atom() | String.t(), String.t(), String.t() | nil) :: t()
  def agent(role, run_id, name \\ nil)
      when (is_atom(role) or is_binary(role)) and is_binary(run_id) do
    role = to_string(role)

    %__MODULE__{
      name: name || role,
      email: email_for(role),
      origin: :agent,
      run_id: run_id
    }
  end

  @doc """
  `message` with this author's trailers appended, as `git interpret-trailers`
  would read them: a blank line, then one `Key: value` per line.

  Idempotent in the way that matters -- the caller passes a subject, this adds
  the fields -- so a message that already ends in a trailer block is not a case
  callers have to think about.
  """
  @spec message_with_trailers(t(), String.t()) :: String.t()
  def message_with_trailers(%__MODULE__{} = author, message) when is_binary(message) do
    trailers =
      [{origin_trailer(), to_string(author.origin)}, {run_trailer(), author.run_id}]
      |> Enum.reject(fn {_key, value} -> value in [nil, ""] end)
      |> Enum.map_join("\n", fn {key, value} -> "#{key}: #{value}" end)

    String.trim_trailing(message) <> "\n\n" <> trailers <> "\n"
  end

  @doc "The trailer key `studio/FR-064` reads to tell a person from an agent."
  @spec origin_trailer() :: String.t()
  def origin_trailer, do: Lagrange.Platform.Config.product_name() <> "-Origin"

  @doc "The trailer key naming the run an agent's commit was made in."
  @spec run_trailer() :: String.t()
  def run_trailer, do: Lagrange.Platform.Config.product_name() <> "-Run"

  # ⚠️ From the role's value, not its label: the label is the product's words and
  # changes, and this address is read in a `git log` long after a rename.
  defp email_for(role) do
    role
    |> String.replace("_", "-")
    |> Kernel.<>("@agents.#{Lagrange.Config.product_slug()}.local")
  end
end
