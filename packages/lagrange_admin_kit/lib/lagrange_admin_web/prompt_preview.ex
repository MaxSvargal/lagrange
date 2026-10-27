defmodule LagrangeAdminWeb.PromptPreview do
  @moduledoc """
  What a product shows on the prompt page for the subjects it claims by
  prefix (`admin-console/FR-059`): everything a call of the subject is sent
  as a draft (`selected`) would send it, part by part, for the page's
  "What a lane of this method is sent" card (`axonn-admin/FR-051`).
  """
  @moduledoc tier: :extension

  @type part :: %{
          name: atom(),
          label: String.t(),
          owner: atom(),
          edit: String.t() | nil,
          text: String.t(),
          tokens: non_neg_integer()
        }

  @type file :: %{
          name: String.t(),
          owner: atom(),
          bytes: non_neg_integer(),
          text: String.t() | nil
        }

  @type t :: %{
          subject: String.t(),
          system: [part()],
          design: [part()],
          research: [part()],
          workspace: [file()],
          tokens: non_neg_integer()
        }

  @callback render(subject :: String.t(), selected :: struct()) :: {:ok, t()} | {:error, term()}
end
