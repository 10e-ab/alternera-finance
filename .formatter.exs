[
  import_deps: [:phoenix, :ash, :ash_postgres, :ecto, :ecto_sql],
  subdirectories: ["priv/resource_repo/migrations"],
  plugins: [Spark.Formatter, Phoenix.LiveView.HTMLFormatter],
  inputs: ["*.{heex,ex,exs}", "{config,lib,test,scripts}/**/*.{heex,ex,exs}"]
]
