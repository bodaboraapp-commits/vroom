defmodule VirtualStage.Cms do
  @moduledoc """
  Content management for the public landing page. Contents are keyed rows so the
  admin can edit copy safely without exposing arbitrary database writes.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Cms.Content
  alias VirtualStage.Repo

  @default_tagline "Commuter together"
  @default_app_name "Vroom"
  @default_colour_scheme "blue"

  @colour_schemes [
    {"blue", "Ocean Blue", "#0284C7", "#E0F2FE", "#075985"},
    {"emerald", "Stage Emerald", "#059669", "#D1FAE5", "#065F46"},
    {"violet", "Twilight Violet", "#7C3AED", "#EDE9FE", "#5B21B6"},
    {"orange", "Sunset Orange", "#EA580C", "#FFEDD5", "#9A3412"},
    {"rose", "Matatu Rose", "#E11D48", "#FFE4E6", "#9F1239"},
    {"teal", "Coast Teal", "#0D9488", "#CCFBF1", "#115E59"}
  ]

  def list_contents do
    Repo.all(from c in Content, order_by: [asc: c.section, asc: c.key])
  end

  @content_cache_key {__MODULE__, :content_map}

  def content_map do
    VirtualStage.Cache.fetch(@content_cache_key, 60_000, fn ->
      list_contents()
      |> Map.new(fn content -> {content.key, content.value || ""} end)
    end)
  end

  def tagline, do: brand().tagline

  @doc "Editable brand identity used by the public site and app chrome."
  def brand do
    values = content_map()
    app_name = clean(values["app_name"]) || @default_app_name
    tagline = clean(values["tagline"]) || @default_tagline
    colour_scheme = normalize_colour_scheme(values["colour_scheme"])

    %{
      app_name: app_name,
      tagline: tagline,
      colour_scheme: colour_scheme,
      colour_scheme_label: colour_scheme_label(colour_scheme),
      primary: scheme_colour(colour_scheme, 2),
      soft: scheme_colour(colour_scheme, 3),
      deep: scheme_colour(colour_scheme, 4),
      theme_style:
        "--color-brand-cyan: #{scheme_colour(colour_scheme, 2)}; " <>
          "--color-brand-cyan-soft: #{scheme_colour(colour_scheme, 3)}; " <>
          "--color-brand-cyan-deep: #{scheme_colour(colour_scheme, 4)};"
    }
  end

  def app_name, do: brand().app_name

  def colour_schemes, do: Enum.map(@colour_schemes, fn {key, label, _, _, _} -> {label, key} end)

  def colour_scheme_options, do: @colour_schemes

  def normalize_colour_scheme(value) when is_binary(value) do
    if Enum.any?(@colour_schemes, fn {key, _, _, _, _} -> key == value end),
      do: value,
      else: @default_colour_scheme
  end

  def normalize_colour_scheme(_value), do: @default_colour_scheme

  defp colour_scheme_label(key) do
    case Enum.find(@colour_schemes, fn {scheme, _, _, _, _} -> scheme == key end) do
      {_key, label, _, _, _} -> label
      _ -> "Vroom Blue"
    end
  end

  defp scheme_colour(key, position) do
    case Enum.find(@colour_schemes, fn {scheme, _, _, _, _} -> scheme == key end) do
      nil -> elem(List.first(@colour_schemes), position)
      tuple -> elem(tuple, position)
    end
  end

  defp clean(value) when is_binary(value) do
    value = String.trim(value)
    if value == "", do: nil, else: value
  end

  defp clean(_value), do: nil

  def update_contents(values) when is_map(values) do
    VirtualStage.Cache.invalidate(@content_cache_key)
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
