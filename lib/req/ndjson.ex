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
  def decode_init(:buffer) do
    {:buffer, [], []}
  end

  def decode_init(:stream) do
    {:stream, []}
  end

  @doc false
  def decode_chunk({:buffer, buffer, values}, data) do
    with {:ok, new_values, buffer} <- split_lines(buffer, data) do
      {:ok, nil, {:buffer, buffer, Enum.reverse(new_values, values)}}
    end
  end

  def decode_chunk({:stream, buffer}, data) do
    with {:ok, values, buffer} <- split_lines(buffer, data) do
      {:ok, values, {:stream, buffer}}
    end
  end

  @doc false
  def decode_finish({:buffer, buffer, values}) do
    with {:ok, tail} <- decode_tail(buffer) do
      {:ok, Enum.reverse(values, tail)}
    end
  end

  def decode_finish({:stream, buffer}) do
    decode_tail(buffer)
  end

  @doc false
  def decode_close(_state) do
    :ok
  end

  defp split_lines(buffer, data) do
    case :binary.split(data, "\n", [:global]) do
      [""] ->
        {:ok, [], buffer}

      [fragment] ->
        {:ok, [], [copy_sub_binary(fragment) | buffer]}

      [first | rest] ->
        first_line = IO.iodata_to_binary(Enum.reverse(buffer, [first]))
        decode_lines([first_line | rest], [])
    end
  end

  defp copy_sub_binary(bin) do
    if byte_size(bin) < :binary.referenced_byte_size(bin) do
      :binary.copy(bin)
    else
      bin
    end
  end

  defp decode_lines([""], values), do: {:ok, Enum.reverse(values), []}
  defp decode_lines([tail], values), do: {:ok, Enum.reverse(values), [copy_sub_binary(tail)]}

  defp decode_lines([line | lines], values) do
    if String.trim(line) == "" do
      decode_lines(lines, values)
    else
      with {:ok, value} <- decode_json(line) do
        decode_lines(lines, [value | values])
      end
    end
  end

  defp decode_tail([]), do: {:ok, []}

  defp decode_tail(buffer) do
    buffer = buffer |> Enum.reverse() |> IO.iodata_to_binary()

    if String.trim(buffer) == "" do
      {:ok, []}
    else
      with {:ok, value} <- decode_json(buffer) do
        {:ok, [value]}
      end
    end
  end

  defp decode_json(binary) do
    case JSON.decode(binary) do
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
