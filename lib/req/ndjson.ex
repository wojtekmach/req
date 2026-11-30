defmodule Req.NDJSON do
  @moduledoc """
  [NDJSON] decoding.

  Each line is decoded as a separate JSON document. This module is used by `Req.Decode` on
  `application/x-ndjson` and `application/ndjson`.

  [NDJSON]: https://github.com/ndjson/ndjson-spec

  ## Examples

      iex> {:ok, resp, acc} =
      ...>   Req.stream(
      ...>     "http://httpbingo.org/stream/2",
      ...>     [],
      ...>     fn data, _resp, acc ->
      ...>       IO.inspect(data)
      ...>       {:cont, acc}
      ...>     end,
      ...>     decoders: [text: :ndjson] # endpoint sends content-type: text/plain
      ...>                               # so let's force ndjson.
      ...>   )
      # Output: %{"id" => 0, ...}
      # Output: %{"id" => 1, ...}
      iex> resp.status
      200
      iex> resp.body
      nil
  """

  @doc false
  def decode_init(:buffer, req) do
    {:buffer, req.options[:json_library] || Req.JSON, "", []}
  end

  def decode_init(:stream, req) do
    {:stream, req.options[:json_library] || Req.JSON, ""}
  end

  @doc false
  def decode_chunk({:buffer, json_library, buffer, values}, data) do
    with {:ok, new_values, buffer} <- split_lines(json_library, buffer, data) do
      {:ok, nil, {:buffer, json_library, buffer, Enum.reverse(new_values, values)}}
    end
  end

  def decode_chunk({:stream, json_library, buffer}, data) do
    with {:ok, values, buffer} <- split_lines(json_library, buffer, data) do
      {:ok, values, {:stream, json_library, buffer}}
    end
  end

  @doc false
  def decode_finish({:buffer, json_library, buffer, values}) do
    with {:ok, tail} <- decode_tail(json_library, buffer) do
      {:ok, Enum.reverse(values, tail)}
    end
  end

  def decode_finish({:stream, json_library, buffer}) do
    decode_tail(json_library, buffer)
  end

  @doc false
  def decode_close(_state) do
    :ok
  end

  defp split_lines(json_library, buffer, data) do
    parts = String.split(buffer <> data, "\n")
    {lines, [buffer]} = Enum.split(parts, -1)
    decode_lines(json_library, lines, [], buffer)
  end

  defp decode_lines(json_library, [line | lines], values, buffer) do
    if String.trim(line) == "" do
      decode_lines(json_library, lines, values, buffer)
    else
      with {:ok, value} <- decode_json(json_library, line) do
        decode_lines(json_library, lines, [value | values], buffer)
      end
    end
  end

  defp decode_lines(_json_library, [], values, buffer) do
    {:ok, Enum.reverse(values), buffer}
  end

  defp decode_tail(json_library, buffer) do
    if String.trim(buffer) == "" do
      {:ok, []}
    else
      with {:ok, value} <- decode_json(json_library, buffer) do
        {:ok, [value]}
      end
    end
  end

  defp decode_json(json_library, binary) do
    case json_library.decode(binary) do
      {:ok, decoded} ->
        {:ok, decoded}

      {:error, {:unexpected_end, offset}} ->
        {:error,
         %JSON.DecodeError{
           message: "unexpected end of JSON binary at position (byte offset) #{offset}",
           data: binary,
           offset: offset
         }}

      {:error, {:invalid_byte, offset, byte}} ->
        {:error,
         %JSON.DecodeError{
           message: "invalid byte #{byte} at position (byte offset) #{offset}",
           data: binary,
           offset: offset
         }}

      {:error, {:unexpected_sequence, offset, bytes}} ->
        {:error,
         %JSON.DecodeError{
           message: "unexpected sequence #{inspect(bytes)} at position (byte offset) #{offset}",
           data: binary,
           offset: offset
         }}
    end
  end
end
