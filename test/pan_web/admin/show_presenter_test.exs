defmodule PanWeb.Admin.ShowPresenterTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias PanWeb.Admin.ShowPresenter

  defp render_string(value) do
    render_component(&ShowPresenter.render/1, record: %{uri: value}, field: :uri, type: :string)
  end

  test "a web address is a link" do
    html = render_string("https://example.com/feed?a=1")

    assert html =~ ~s(href="https://example.com/feed?a=1")
    assert html =~ ~s(rel="noopener noreferrer")
  end

  test "HTML in a web address is escaped (#823)" do
    html = render_string(~s|https://example.com/"><img src=x onerror=alert(1)>|)

    refute html =~ "<img"
    assert html =~ "&lt;img"
  end

  test "other text is no link" do
    refute render_string("<b>text</b>") =~ "<a"
    refute render_string("<b>text</b>") =~ "<b>"
  end
end
