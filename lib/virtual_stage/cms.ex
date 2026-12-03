defmodule VirtualStage.Cms do
  @moduledoc """
  Content management for the public landing page. Contents are keyed rows so the
  admin can edit copy safely without exposing arbitrary database writes.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Cms.Content
  alias VirtualStage.Repo

  @default_tagline "Commuter together"

  def list_contents do
    Repo.all(from c in Content, order_by: [asc: c.section, asc: c.key])
  end

  def content_map do
    list_contents()
    |> Map.new(fn content -> {content.key, content.value || ""} end)
  end

  def tagline do
    case Repo.get_by(Content, key: "tagline") do
      %Content{value: value} when is_binary(value) and value != "" -> value
      _ -> @default_tagline
    end
  end

  def update_contents(values) when is_map(values) do
    contents = list_contents()

    contents
    |> Enum.reduce(Ecto.Multi.new(), fn content, multi ->
      case Map.fetch(values, content.key) do
        {:ok, value} when is_binary(value) ->
          Ecto.Multi.update(
            multi,
            {:content, content.id},
            Content.changeset(content, %{value: value})
          )

        _ ->
          multi
      end
    end)
    |> Repo.transaction()
    |> case do
      {:ok, _updated} -> {:ok, content_map()}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def update_contents(_values), do: {:error, :invalid}
end
