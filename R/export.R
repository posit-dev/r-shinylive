#' Export a Shiny app to a directory
#'
#' This function exports a Shiny app to a directory, which can then be served
#' using `httpuv`.
#'
#' @param appdir Directory containing the application.
#' @param destdir Destination directory. Keep `appdir` and `destdir` as
#'   separate folders, like `export("myapp", "site")`. `destdir` must not be
#'   `appdir` or a folder that holds `appdir`, so `export(".", ".")` and
#'   `export("myapp", ".")` are errors. A `destdir` inside `appdir`, like
#'   `export(".", "site")`, works (it is left out of the app), but is not
#'   recommended.
#' @param subdir Subdirectory of `destdir` to write the app to.
#' @param quiet Suppress console output during export. Follows the global
#'   `shinylive.quiet` option or defaults to `FALSE` in interactive sessions if
#'   not set.
#' @param verbose `r lifecycle::badge('deprecated')` Use `quiet` instead.
#' @param wasm_packages Download and include binary WebAssembly packages as part
#'   of the output app's static assets. Logical, defaults to `TRUE`. The default
#'   value can be changed by setting the environment variable
#'   `SHINYLIVE_WASM_PACKAGES` to `TRUE` or `1` to enable, `FALSE`, `0`, or an
#'   empty string to disable. (On Windows, a variable set to an empty string is
#'   removed, so the default is used.)
#'
#'   The CRAN package `webr` is never included. webR has its own built-in
#'   package named `webr` (with functions like `webr::install()`), and it is
#'   loaded before the app starts, so the CRAN package can't be loaded in
#'   Shinylive. If your app needs functions from the CRAN `webr` package, copy
#'   them into your app's code instead. Packages that the CRAN `webr` package
#'   uses, like `moonBook` or `rrtable`, are still included when your app uses
#'   them directly.
#' @param package_cache Cache downloaded binary WebAssembly packages. Defaults
#'   to `TRUE`.
#'
#'   Packages already in `destdir` are kept, even when the app no longer uses
#'   them, because several apps may share `destdir` (each in its own
#'   `subdir`). They are still included in the exported site. To leave out
#'   packages that no app uses, export to an empty `destdir`.
#' @param max_filesize Maximum file size for bundling of WebAssembly package
#'   assets. Parsed by [fs::fs_bytes()]. Defaults to `"100MB"`. The default
#'   value can be changed by setting the environment variable
#'   `SHINYLIVE_DEFAULT_MAX_FILESIZE`. Set to `Inf`, `NA` or `-1` (or `"Inf"`,
#'   `"NA"` or `"-1"`) to disable.
#' @param assets_version The version of the Shinylive assets to use in the
#'   exported app. One of:
#'
#'   * A series, such as `"0.11.*"`: the newest matching release.
#'   * `"latest"` (or `"*"`): the newest release.
#'   * An exact version, such as `"0.11.0"`. Use this for builds that must
#'     repeat exactly.
#'
#'   For a series or `"latest"`, GitHub is checked for new releases at most
#'   once a day (once an hour after a failed check). If the check fails, the
#'   newest known match (in the saved list or already downloaded) is used with
#'   a warning. If nothing matches, it is an error, except that the default
#'   series falls back to `"0.11.0"`. To avoid the check, use an exact
#'   version, such as `"0.11.0"`.
#'
#'   When `NULL` (the default), the `SHINYLIVE_ASSETS_VERSION` environment
#'   variable is used if set, and otherwise the default series of this version
#'   of \pkg{shinylive} (`"0.11.*"`). Versions outside the default series may not work with this
#'   release of \pkg{shinylive}. See the
#'   [shinylive asset releases](https://github.com/posit-dev/shinylive/releases)
#'   for the available versions.
#' @param template_dir Path to a custom template directory to use when exporting
#'   the shinylive app. The template can be copied from the shinylive assets
#'   using: `fs::path(shinylive:::assets_dir(), "export_template")`.
#' @param template_params A list of parameters to pass to the template. The
#'   supported parameters depends on the template being used. Custom templates
#'   may support additional parameters (see `template_dir` for instructions on
#'   creating a custom template or to find the current shinylive assets'
#'   templates).
#'
#'   With shinylive assets > 0.4.1, the default export template supports the
#'   following parameters:
#'
#'   1. `title`: The title of the app. Defaults to `"Shiny App"`.
#'   2. `include_in_head`, `include_before_body`, `include_after_body`: Raw
#'      HTML to be included in the `<head>`, just after the opening `<body>`,
#'      or just before the closing `</body>` tag, respectively.
#' @param ... Ignored
#' @export
#' @return Nothing. The app is exported to `destdir`. Instructions for serving
#' the directory are printed to stdout.
#' @examplesIf rlang::is_interactive()
#' app_dir <- system.file("examples", "01_hello", package = "shiny")
#' out_dir <- tempfile("shinylive-export")
#'
#' # Export the app to a directory
#' export(app_dir, out_dir)
#'
#' # Serve the exported directory
#' if (require(httpuv)) {
#'   httpuv::runStaticServer(out_dir)
#' }
export <- function(
  appdir,
  destdir,
  ...,
  subdir = "",
  quiet = getOption("shinylive.quiet", !is_interactive()),
  wasm_packages = NULL,
  package_cache = TRUE,
  max_filesize = NULL,
  assets_version = NULL,
  template_dir = NULL,
  template_params = list(),
  verbose = deprecated()
) {
  if (!missing(verbose)) {
    lifecycle::deprecate_warn("0.2.0", "export(verbose)", "export(quiet)")
    if (missing(quiet)) {
      quiet <- !verbose
    }
  }

  local_quiet(quiet)
  cli_alert_info("Exporting Shiny app from: {.path {appdir}}")
  cli_alert("Destination: {.path {destdir}}")

  wasm_packages <- wasm_packages %||% sys_env_wasm_packages()

  if (!fs::is_dir(appdir)) {
    cli::cli_abort(
      "{.var appdir} must be a directory, but was provided {.path {appdir}}."
    )
  }
  if (
    !(fs::file_exists(fs::path(appdir, "app.R")) ||
      fs::file_exists(fs::path(appdir, "server.R")))
  ) {
    cli::cli_abort(
      "Directory {.path {appdir}} does not contain an app.R or server.R file."
    )
  }

  appdir_cmp <- comparable_path(appdir)
  destdir_cmp <- comparable_path(destdir)
  if (appdir_cmp == destdir_cmp) {
    cli::cli_abort(c(
      "{.var destdir} must be a different folder than {.var appdir} ({.path {appdir}}).",
      i = "Use separate folders, like {.code export(\"myapp\", \"site\")}."
    ))
  }
  if (fs::path_has_parent(appdir_cmp, destdir_cmp)) {
    cli::cli_abort(c(
      "{.var appdir} ({.path {appdir}}) must not be inside {.var destdir} ({.path {destdir}}).",
      i = "Use separate folders, like {.code export(\"myapp\", \"site\")}."
    ))
  }

  subdir <- check_subdir(subdir)

  # Resolve after the argument checks: it may use the network or download
  assets_version <- resolve_assets_version(
    assets_version_input(assets_version)
  )

  if (!fs::dir_exists(destdir)) {
    fs::dir_create(destdir)
  }

  cp_funcs <- create_copy_fn(overwrite = FALSE)
  mark_file <- cp_funcs$mark_file
  copy_files <- cp_funcs$copy_files

  assets_path <- assets_dir(version = assets_version)

  # =========================================================================
  # Copy the base dependencies for shinylive/ distribution. This does not
  # include the R package files.
  # =========================================================================

  # When exporting, we know it is only an R app. So remove python support
  base_files <- c(
    shinylive_common_files("base", version = assets_version),
    shinylive_common_files("r", version = assets_version)
  )

  if (!is_quiet()) {
    cli::cli_progress_bar(
      "Copying base Shinylive files",
      total = length(base_files),
      type = "tasks"
    )
  }

  for (base_file in base_files) {
    src_path <- file.path(assets_path, base_file)
    dest_path <- file.path(destdir, base_file)

    if (!is_quiet()) {
      cli::cli_progress_update()
    }
    mark_file(src_path, dest_path)
  }

  # lapply(base_files, function(base_file) {
  #   src_path <- fs::path(assets_path, base_file)
  #   dest_path <- fs::path(destdir, base_file)
  #   if (verbose) {
  #     p$tick()
  #   }

  #   # Add file to copy list
  #   copy_fn(src_path, dest_path)
  # })
  # Copy all files in one call
  copy_files()
  cli_progress_done()

  # =========================================================================
  # Load each app's contents into a list[FileContentJson]
  # =========================================================================
  app_info <- app_info_obj(
    appdir,
    subdir,
    read_app_files(appdir, destdir)
  )

  # # =========================================================================
  # # Copy dependencies from shinylive/pyodide/
  # # =========================================================================
  # if full_shinylive:
  #     package_files = _utils.listdir_recursive(assets_path / "shinylive" / "pyodide")
  #     # Some of the files in this dir are base files; don't copy them.
  #     package_files = [
  #         file
  #         for file in package_files
  #         if os.path.join("shinylive", "pyodide", file) not in base_files
  #     ]

  # else:
  #     deps = _deps.base_package_deps() + _deps.find_package_deps(app_info["files"])

  #     package_files: list[str] = [dep["file_name"] for dep in deps]

  #     print(
  #         f"Copying imported packages from {assets_path}/shinylive/pyodide/ to {destdir}/shinylive/pyodide/",
  #         file=sys.stderr,
  #     )
  #     verbose_print(" ", ", ".join(package_files))

  # for filename in package_files:
  #     src_path = assets_path / "shinylive" / "pyodide" / filename
  #     dest_path = destdir / "shinylive" / "pyodide" / filename
  #     if not dest_path.parent.exists():
  #         os.makedirs(dest_path.parent)

  #     copy_fn(src_path, dest_path)

  # =========================================================================
  # Copy app package dependencies as Wasm binaries
  # =========================================================================
  if (wasm_packages && wasm_packages_able(assets_version)) {
    download_wasm_packages(
      appdir,
      destdir,
      package_cache,
      max_filesize,
      r_version = assets_webr_r_version(assets_version)
    )
  }

  # =========================================================================
  # For each app, write the index.html, edit/index.html, and app.json in
  # destdir/subdir.
  # =========================================================================
  write_app_json(
    app_info,
    destdir,
    template_dir = template_dir %||% fs::path(assets_path, "export_template"),
    quiet = quiet,
    template_params = template_params
  )

  # Escape backslashes in destdir because Windows
  destdir_esc <- gsub("\\\\", "\\\\\\\\", destdir)

  cli_alert_success("Shinylive app export complete.")
  cli_alert_info("Run the following in an R session to serve the app:")
  cli_text('{.run httpuv::runStaticServer("{destdir_esc}")}')

  invisible(destdir)
}

wasm_packages_able <- function(assets_version) {
  if (assets_version < package_version("0.8.0")) {
    cli::cli_warn(c(
      "Can't bundle WebAssembly R packages for legacy Shinylive assets version: {assets_version}.",
      "i" = "Use Shinylive assets version 0.8.0 or later to bundle WebAssembly R package binaries."
    ))
    FALSE
  } else {
    TRUE
  }
}

# Check that `subdir` stays inside `destdir`, and drop empty and `.` parts so
# that `REL_PATH` in the export template points back to `destdir`
check_subdir <- function(subdir, call = rlang::caller_env()) {
  if (!is.character(subdir) || length(subdir) != 1 || is.na(subdir)) {
    cli::cli_abort("{.var subdir} must be a single string.", call = call)
  }
  if (fs::is_absolute_path(subdir)) {
    cli::cli_abort(
      "{.var subdir} was supplied an absolute path ({.path {subdir}}), but only relative paths are allowed.",
      call = call
    )
  }
  parts <- strsplit(subdir, "[/\\\\]")[[1]]
  parts <- parts[!parts %in% c("", ".")]
  if (".." %in% parts) {
    cli::cli_abort(
      "{.var subdir} must not contain {.val ..} ({.path {subdir}}).",
      call = call
    )
  }
  paste(parts, collapse = "/")
}
