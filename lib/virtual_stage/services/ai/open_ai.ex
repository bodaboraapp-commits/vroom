defmodule VirtualStage.Services.AI.OpenAI do
  @moduledoc """
  OpenAI compatible structured-output client (works with OpenAI, Azure OpenAI
  proxies and Gemini's OpenAI compatible endpoint).

  All requests use `response_format: %{type: "json_object"}`, a strict timeout and
  never raise: failures are returned as `{:error, reason}` so `Services.AI` can
  fall back to local heuristics.
  """

  require Logger

  def complete(messages, opts \\ %{}) do
    config = Application.get_env(:virtual_stage, :ai, [])
    api_key = config[:api_key]
    base_url = String.trim_trailing(config[:base_url] || "https://api.openai.com/v1", "/")
    timeout = Map.get(opts, :timeout, 5_000)

    model =
      if opts[:images] do
        config[:vision_model] || config[:model] || "gpt-4o-mini"
      else
        config[:model] || "gpt-4o-mini"
      end

    body = %{
      model: model,
      messages: inject_images(messages, opts[:images]),
      temperature: 0.2,
      response_format: %{type: "json_object"}
    }

    try do
      case Req.post(base_url <> "/chat/completions",
             json: body,
             headers: [{"Authorization", "Bearer " <> api_key}],
             receive_timeout: timeout,
             retry: false
           ) do
        {:ok, %{status: 200, body: %{"choices" => [%{"message" => %{"content" => content}} | _]}}} ->
          case Jason.decode(content) do
            {:ok, decoded} -> {:ok, decoded}
            {:error, reason} -> {:error, {:invalid_json, reason}}
          end

        {:ok, %{status: status, body: body}} ->
          Logger.warning(
            "[AI] OpenAI returned #{status}: #{inspect(body) |> String.slice(0, 300)}"
          )

          {:error, {:http_error, status}}

        {:error, reason} ->
          {:error, reason}
      end
    rescue
      error ->
        Logger.warning("[AI] OpenAI request raised: #{inspect(error)}")
        {:error, :request_failed}
    catch
      kind, reason ->
        Logger.warning("[AI] OpenAI request #{kind}: #{inspect(reason)}")
        {:error, :request_failed}
    end
  end

  defp inject_images(messages, images) when is_list(images) and images != [] do
    images = Enum.reject(images, &is_nil/1)

    case List.last(messages) do
      %{role: "user"} = last ->
        content = [
          %{type: "text", text: last.content}
          | Enum.map(images, fn url -> %{type: "image_url", image_url: %{url: url}} end)
        ]

        List.replace_at(messages, -1, %{last | content: content})

      _ ->
        messages
    end
  end

  defp inject_images(messages, _images), do: messages
end
