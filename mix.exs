defmodule AlterneraResourcesFinance.MixProject do
  use Mix.Project

  @version "0.9.1"
  @source_url "https://github.com/10e-ab/alternera-finance"

  def project do
    [
      app: :alternera_resources_finance,
      version: @version,
      description:
        "Finance reference data for Alternera: currencies, exchange rates, units of measure and VAT codes, as a resource package the proxy hosts.",
      package: package(),
      docs: docs(),
      source_url: @source_url,
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp deps do
    [
      sdk(:alternera_resource_sdk),
      # The VAT codes' and units' own actions.
      sdk(:alternera_resource_ui),
      {:lazy_html, ">= 0.1.0", only: :test},
      # Spark.Formatter (see .formatter.exs) needs it.
      {:sourceror, "~> 1.7", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["Apache-2.0"],
      links: %{"GitHub" => @source_url, "Alternera" => "https://github.com/10e-ab/alternera"},
      # priv: the migrations the proxy runs (`priv/resource_repo/migrations`
      # beside the compiled package), the resource snapshots and the example
      # rates. docs/user.md is the user guide page, read at compile time.
      files: ~w(lib priv docs/user.md mix.exs .formatter.exs README.md LICENSE NOTICE)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md"],
      source_ref: "v#{@version}",
      source_url_pattern: "#{@source_url}/blob/v#{@version}/%{path}#L%{line}"
    ]
  end

  # The SDK's packages from Hex (their source is github.com/10e-ab/alternera-sdk),
  # or from a checkout of that repository when ALTERNERA_SDK_PATH names one,
  # while a contract and this code change together. Overridden only in a
  # checkout, where the SDK's packages name each other by path: Hex refuses to
  # build a package with an overridden dependency.
  defp sdk(app) do
    case System.get_env("ALTERNERA_SDK_PATH") do
      unset when unset in [nil, ""] ->
        {app, "~> 0.10.0"}

      checkout ->
        # Absolute only: Mix evaluates a package's mix.exs from that package's
        # directory, where a relative path names somewhere else.
        if Path.type(checkout) != :absolute,
          do: Mix.raise("ALTERNERA_SDK_PATH must be an absolute path, got: #{checkout}")

        {app, path: Path.join(checkout, Atom.to_string(app)), override: true}
    end
  end
end
