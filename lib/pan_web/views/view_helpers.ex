defmodule PanWeb.ViewHelpers do
  alias HtmlSanitizeEx.Scrubber.MarkdownWithoutImages
  alias PanWeb.Live.Icon
  alias Phoenix.HTML

  def icon(name), do: icon(name, class: "h-5 w-5 inline")

  def icon(name, class: class) do
    Icon.to_string(name, class: class)
    |> HTML.raw()
  end

  def nav_icon(name), do: icon(name, class: "h-5 w-5 inline")

  # User written markdown (persona long descriptions, curations): GitHub
  # flavoured tables, strikethrough and autolinks, raw HTML and images dropped.
  # `sourcepos: true` marks the elements with their source positions, for the
  # selection highlight in the pad preview.
  def markdown(content, options \\ [])
  def markdown(nil, _options), do: nil

  def markdown(content, options) do
    content
    |> MDEx.to_html!(
      extension: [table: true, strikethrough: true, autolink: true],
      render: [sourcepos: Keyword.get(options, :sourcepos, false)]
    )
    |> MarkdownWithoutImages.sanitize()
    |> HTML.raw()
  end

  def truncate_string(nil, _len), do: ""

  def truncate_string(string, len) do
    if String.length(string) > len - 3 do
      String.slice(string, 0, len - 3) <> "..."
    else
      string
    end
  end

  def my_safe_to_string({:safe, string}), do: HTML.safe_to_string({:safe, string})
  def my_safe_to_string(string), do: string
end
