defmodule PanWeb.Api.Docs do
  @moduledoc """
  Prepares the OpenAPI spec for the documentation page at `/docs/api`
  (`PanWeb.Live.Docs.Api`): references resolved, types as text, a curl example
  for every endpoint.
  """
  alias OpenApiSpex.{Operation, Parameter, Reference, Schema}

  @methods [:get, :post, :put, :patch, :delete]

  @doc "The described endpoints by tag, those without a token first: `[{tag, [endpoint]}]`."
  def endpoints(spec) do
    for {path, item} <- spec.paths,
        method <- @methods,
        %Operation{} = operation <- [Map.get(item, method)] do
      endpoint(spec, path, method, operation)
    end
    |> Enum.sort_by(&{&1.token?, &1.path, &1.method})
    |> Enum.group_by(& &1.tag)
    |> Enum.sort()
  end

  @doc "The JSON:API resources: `[%{name: name, type: type, fields: fields, ...}]`."
  def objects(spec) do
    for {name, %Schema{properties: %{attributes: attributes, type: type}} = schema} <-
          Enum.sort(spec.components.schemas) do
      %{
        name: name,
        type: hd(type.enum),
        fields: fields(attributes),
        relationships: relationships(schema)
      }
    end
  end

  defp endpoint(spec, path, method, operation) do
    token? = operation.security not in [nil, []]
    body = body(spec, operation.requestBody)

    %{
      id: operation.operationId,
      tag: hd(operation.tags),
      method: method |> Atom.to_string() |> String.upcase(),
      path: path,
      summary: operation.summary,
      description: operation.description,
      token?: token?,
      parameters: Enum.flat_map(operation.parameters, &parameter/1),
      body: body,
      paginated?: Enum.any?(operation.parameters, &(&1.name == :page)),
      responses: Enum.map(Enum.sort(operation.responses), &response(spec, &1)),
      curl: curl(url(spec, path, operation.parameters), method, token?, body)
    }
  end

  # page[number] and page[size]
  defp parameter(%Parameter{style: :deepObject} = parameter) do
    for field <- fields(parameter.schema) do
      %{
        field
        | name: "#{parameter.name}[#{field.name}]",
          description: field.description || parameter.description
      }
    end
  end

  defp parameter(%Parameter{} = parameter) do
    [
      %{
        name: to_string(parameter.name),
        type: type(parameter.schema),
        required: parameter.required == true,
        description: parameter.description
      }
    ]
  end

  defp body(_spec, nil), do: nil

  defp body(spec, request_body) do
    {_media_type, %{schema: schema}} = request_body.content |> Enum.sort() |> hd()
    schema = resolve(spec, schema)

    %{
      media_types: request_body.content |> Map.keys() |> Enum.sort(),
      fields: fields(schema),
      example: schema.example || property_examples(schema)
    }
  end

  defp property_examples(schema) do
    for {name, %Schema{example: example}} when not is_nil(example) <- schema.properties,
        into: %{},
        do: {name, example}
  end

  defp response(spec, {status, response}) do
    schema =
      with %{} = content <- response.content,
           [{_media_type, %{schema: schema}} | _] <- Map.to_list(content) do
        resolve(spec, schema)
      else
        _ -> nil
      end

    %{
      status: status,
      description: response.description,
      headers:
        Enum.map(response.headers || %{}, fn {name, header} -> {name, header.description} end),
      error?: is_integer(status) and status >= 400
    }
    |> Map.merge(data(spec, schema))
  end

  # the resource in `data` and the ones that can be in `included`
  defp data(spec, %Schema{properties: %{data: data} = properties}) do
    {list?, reference} =
      case data do
        %Schema{type: :array, items: items} -> {true, items}
        other -> {false, other}
      end

    resource = resolve(spec, reference)

    %{
      list?: list?,
      object: resource.title,
      fields: fields(resource.properties[:attributes]),
      included: included(properties[:included])
    }
  end

  defp data(_spec, _schema),
    do: %{list?: false, object: nil, fields: [], included: []}

  defp included(nil), do: []

  defp included(%Schema{items: %Schema{oneOf: references}}),
    do: references |> Enum.map(&reference_name/1) |> Enum.sort()

  defp relationships(%Schema{properties: %{relationships: relationships}}),
    do: relationships.properties |> Map.keys() |> Enum.map(&to_string/1) |> Enum.sort()

  defp relationships(_schema), do: []

  # required ones first
  defp fields(nil), do: []

  defp fields(%Schema{} = schema) do
    required = schema.required || []

    schema.properties
    |> Enum.map(fn {name, property} ->
      %{
        name: to_string(name),
        type: type(property),
        required: name in required,
        description: Map.get(property, :description)
      }
    end)
    |> Enum.sort_by(&{not &1.required, &1.name})
  end

  defp type(%Reference{} = reference), do: reference_name(reference)

  defp type(%Schema{format: :binary}), do: "file"

  defp type(%Schema{} = schema) do
    [to_string(schema.type), values(schema), length_range(schema), range(schema), default(schema)]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
  end

  defp values(%Schema{enum: [_ | _] = values}), do: Enum.map_join(values, " or ", &inspect/1)

  defp values(%Schema{format: format}) when format in [:date, :email, :uri, :uuid],
    do: to_string(format)

  defp values(_schema), do: nil

  defp length_range(%Schema{minLength: nil, maxLength: nil}), do: nil
  defp length_range(%Schema{minLength: min, maxLength: nil}), do: "at least #{min} characters"
  defp length_range(%Schema{minLength: nil, maxLength: max}), do: "up to #{max} characters"
  defp length_range(%Schema{minLength: min, maxLength: max}), do: "#{min}–#{max} characters"

  defp range(%Schema{minimum: nil, maximum: nil}), do: nil
  defp range(%Schema{minimum: min, maximum: nil}), do: "from #{min}"
  defp range(%Schema{minimum: nil, maximum: max}), do: "up to #{max}"
  defp range(%Schema{minimum: min, maximum: max}), do: "#{min}–#{max}"

  defp default(%Schema{default: nil}), do: nil
  defp default(%Schema{default: default}), do: "default #{default}"

  defp resolve(spec, %Reference{} = reference),
    do: Map.fetch!(spec.components.schemas, reference_name(reference))

  defp resolve(_spec, schema), do: schema

  defp reference_name(%Reference{"$ref": "#/components/schemas/" <> name}), do: name

  defp url(spec, path, parameters) do
    path =
      for %Parameter{in: :path} = parameter <- parameters, reduce: path do
        path -> String.replace(path, "{#{parameter.name}}", example(parameter))
      end

    query =
      for %Parameter{in: :query, required: true} = parameter <- parameters,
          pair <- query_examples(parameter),
          do: pair

    query = if query == [], do: "", else: "?" <> URI.encode_query(query)
    hd(spec.servers).url <> path <> query
  end

  # filter[podcast]=science
  defp query_examples(%Parameter{style: :deepObject, example: example, name: name}),
    do: for({key, value} <- example, do: {"#{name}[#{key}]", value})

  defp query_examples(parameter), do: [{parameter.name, example(parameter)}]

  defp example(%Parameter{example: nil}), do: "1"
  defp example(%Parameter{example: example}), do: to_string(example)

  defp curl(url, method, token?, body) do
    data = curl_data(body)

    [
      curl_method(method, data),
      if(token?, do: [~s(-H "Authorization: Bearer $TOKEN")], else: []),
      data,
      [~s("#{url}")]
    ]
    |> Enum.concat()
    |> Enum.join(" \\\n  ")
    |> then(&("curl " <> &1))
  end

  # curl takes GET without data and POST with data by itself
  defp curl_method(:get, _data), do: []
  defp curl_method(:post, [_ | _]), do: []
  defp curl_method(method, _data), do: ["-X #{method |> Atom.to_string() |> String.upcase()}"]

  defp curl_data(nil), do: []

  defp curl_data(%{media_types: media_types, example: example}) do
    option = if media_types == ["multipart/form-data"], do: "-F", else: "--data-urlencode"
    for {key, value} <- Enum.sort(example), do: ~s(#{option} "#{key}=#{value}")
  end
end
