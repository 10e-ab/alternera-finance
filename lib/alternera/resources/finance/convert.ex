defmodule Alternera.Resources.Finance.Convert do
  @moduledoc """
  The units of measure's **Convert**: an amount in one unit, in another of
  the same base unit. It reads the two units in the caller's tenant, as the
  caller, and changes nothing.

  It is the Ash action `UnitOfMeasure.convert` (`run/3`), which the REST
  API (`GET …/unit_of_measure/convert?amount=2&from=KG&to=G`) and the MCP
  tool `run_resource_calculation` run, and the page's Convert button
  (`handle_action/4`) runs that same action.
  """

  use Alternera.Resource.UI, :handler
  use Ash.Resource.Actions.Implementation

  require Ash.Query
  require Logger

  alias Alternera.Resources.Finance.UnitOfMeasure
  alias Ash.Error.Action.InvalidArgument

  # The significant digits `show_result/1` keeps.
  @shown_digits 12

  @impl Alternera.Resource.UI.ActionHandler
  def handle_action(:convert, :resource, input, ctx) do
    UnitOfMeasure
    |> Ash.ActionInput.for_action(:convert, input, UI.opts(ctx))
    |> Ash.run_action()
    |> case do
      {:ok, %{amount: amount, from: from, to: to, result: result}} ->
        {:ok, "#{show(amount)} #{from} = #{show_result(result)} #{to}"}

      {:error, error} ->
        Logger.warning("Convert of #{inspect(input)} failed: #{inspect(error)}")
        {:error, message(error)}
    end
  end

  @doc """
  What an Ash error from a convert action says, for the action's dialog: each error's
  own message (`KG and L have different base units`), not the error's
  report with its bread crumbs.
  """
  @spec message(term()) :: String.t()
  def message(%{errors: [_ | _] = errors}), do: Enum.map_join(errors, "; ", &message/1)
  def message(%{message: message}) when is_binary(message), do: message
  def message(error) when is_exception(error), do: Exception.message(error)
  def message(error), do: inspect(error)

  @impl Ash.Resource.Actions.Implementation
  def run(input, _opts, context) do
    %{amount: amount, from: from, to: to} = input.arguments
    opts = Ash.Context.to_opts(context)

    with {:ok, from_unit} <- unit(opts, from, :from),
         {:ok, to_unit} <- unit(opts, to, :to),
         {:ok, result} <- convert(amount, from_unit, to_unit) do
      {:ok, %{amount: amount, from: from_unit.code, to: to_unit.code, result: result}}
    else
      {:error, message} when is_binary(message) ->
        {:error, InvalidArgument.exception(field: :to, message: message)}

      {:error, _} = error ->
        error
    end
  end

  @doc """
  `amount` of `from` in `to`: `{:ok, decimal}`, or `{:error, message}` when
  the two have different base units or `to` has a factor of 0. The Unit
  converter in the Workbench uses it too.
  """
  @spec convert(Decimal.t(), struct(), struct()) :: {:ok, Decimal.t()} | {:error, String.t()}
  def convert(amount, from, to) do
    with :ok <- same_base(from, to),
         :ok <- not_zero(to) do
      {:ok, amount |> Decimal.mult(factor(from)) |> Decimal.div(factor(to))}
    end
  end

  @doc "A decimal as it is: no trailing zeros, no exponent."
  @spec show(Decimal.t()) :: String.t()
  def show(decimal), do: decimal |> Decimal.normalize() |> Decimal.to_string(:normal)

  @doc """
  A unit conversion's result as the converter shows it: at most
  #{@shown_digits} significant digits, but every digit before the point,
  with no trailing zeros and no exponent. A division by a factor such as
  453.59237 (G to LB) runs to Decimal's 28 digits, more than any reader
  needs; an amount the reader typed is shown with `show/1`, as it is.
  """
  @spec show_result(Decimal.t()) :: String.t()
  def show_result(decimal) do
    precision = max(@shown_digits, whole_digits(decimal))

    Decimal.Context.with(%{Decimal.Context.get() | precision: precision}, fn ->
      decimal |> Decimal.apply_context() |> show()
    end)
  end

  defp whole_digits(decimal) do
    decimal
    |> Decimal.abs()
    |> Decimal.round(0, :down)
    |> Decimal.to_string(:normal)
    |> String.length()
  end

  # A unit by its code as stored, in any case: `kg` finds `KG`, `mL` stays
  # `mL`. Codes are unique as written, not by case (`mm` and `Mm` are two
  # units), so the exact code is looked up first (on the code's index, and
  # without trusting the database's `lower()` to fold case as Elixir does);
  # only when it names no unit is the case ignored, and a code that then
  # matches several units is refused rather than guessed. An error names
  # the argument (`field`) the code came from.
  defp unit(opts, code, field) do
    code = String.trim(code)

    with {:ok, nil} <- exact_unit(opts, code),
         {:ok, units} <- units_in_any_case(opts, code) do
      case units do
        [unit] ->
          {:ok, unit}

        [] ->
          {:error, InvalidArgument.exception(field: field, message: "There is no unit #{code}")}

        units ->
          codes = units |> Enum.map(& &1.code) |> Enum.sort() |> Enum.join(", ")
          message = "#{code} matches more than one unit (#{codes})"
          {:error, InvalidArgument.exception(field: field, message: message)}
      end
    else
      {:ok, unit} -> {:ok, unit}
      {:error, _} = error -> error
    end
  end

  defp exact_unit(opts, code) do
    UnitOfMeasure
    |> Ash.Query.filter(code == ^code)
    |> Ash.read_one(opts)
    |> logged(code)
  end

  defp units_in_any_case(opts, code) do
    lower = String.downcase(code)

    UnitOfMeasure
    |> Ash.Query.filter(string_downcase(code) == ^lower)
    |> Ash.read(opts)
    |> logged(code)
  end

  defp logged({:error, error} = result, code) do
    Logger.warning("Convert: reading unit #{code} failed: #{inspect(error)}")
    result
  end

  defp logged(result, _code), do: result

  # A factor of 0 is allowed (`min: 0`), but nothing converts into it.
  defp not_zero(unit) do
    if Decimal.eq?(factor(unit), 0),
      do: {:error, "#{unit.code} has a factor of 0; nothing converts into it"},
      else: :ok
  end

  defp same_base(a, b) do
    if base(a) == base(b),
      do: :ok,
      else: {:error, "#{a.code} and #{b.code} have different base units"}
  end

  defp base(unit), do: unit.base_unit_id || unit.id
  defp factor(%{factor: nil}), do: Decimal.new(1)
  defp factor(%{factor: factor}), do: factor
end
