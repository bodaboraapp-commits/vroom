defmodule VirtualStageWeb.PageHTML do
  @moduledoc """
  Public marketing/landing pages rendered by PageController.
  """
  use VirtualStageWeb, :html

  alias VirtualStageWeb.PreviewComponents

  embed_templates "page_html/*"
end
