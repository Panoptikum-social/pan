defmodule PanWeb.Api.SubscriptionView do
  use PanWeb, :view
  use JaSerializer.PhoenixView

  def type(_, _), do: "subscription"

  location(:location)

  attributes([:created, :deleted])

  has_one(:podcast, serializer: PanWeb.Api.PlainPodcastView, include: false)
  has_one(:user, serializer: PanWeb.Api.PlainUserView, include: false)

  def location(subscription, conn) do
    api_subscription_url(conn, :show, subscription)
  end
end
