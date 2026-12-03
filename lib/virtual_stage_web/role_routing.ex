defmodule VirtualStageWeb.RoleRouting do
  @moduledoc """
  Single source of truth for where a chosen view sends a commuter.

  The chosen role lives in the signed session cookie (written by
  `SessionController.choose_role/2`) rather than the database, so switching
  views never needs a migration or extra query.
  """

  alias VirtualStage.Transit

  @roles ["traveler", "driver"]

  def roles, do: @roles

  def valid?(role), do: role in @roles

  def home_path(user, "traveler"), do: traveler_path(user)
  def home_path(user, "driver"), do: driver_path(user)
  def home_path(_user, _role), do: "/choose-role"

  @doc "Rider home: resume an active ride, otherwise the swipe deck."
  def traveler_path(user) do
    cond do
      incomplete_profile?(user) ->
        "/onboarding?role=traveler"

      true ->
        case Transit.active_ride_for(user) do
          nil -> "/explore"
          booking -> "/rides/#{booking.id}"
        end
    end
  end

  @doc "Driver home: whatever is needed next to publish a stage."
  def driver_path(user) do
    cond do
      incomplete_profile?(user) ->
        "/onboarding?role=driver"

      user.kyc_status != :verified ->
        "/verify?next=driver"

      is_nil(Transit.get_vehicle_for(user)) or is_nil(user.pochi_phone_number) ->
        "/onboarding?role=driver"

      true ->
        "/driver"
    end
  end

  def incomplete_profile?(%{full_name: full_name, vibe_tags: vibes}) do
    full_name in [nil, "", "New commuter"] or vibes in [nil, []]
  end

  @doc "Label for the current view."
  def label("traveler"), do: "Rider"
  def label("driver"), do: "Driver"
  def label(_), do: "Commuter"

  @doc "The view a commuter can switch to."
  def other_role("traveler"), do: "driver"
  def other_role(_), do: "traveler"
end
