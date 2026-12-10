# This is the same as the FileContentJson type in TypeScript.
FILE_CONTENT_CLASS <- "shinylive_file_content"
file_content_obj <- function(name, content, type = c("text", "binary")) {
  structure(
    list(
      name = name,
      content = content,
      type = match.arg(type)
    ),
    class = c(FILE_CONTENT_CLASS, "list")
  )
}

APP_INFO_CLASS <- "shinylive_app_info"
app_info_obj <- function(appdir, subdir, files) {
  assert_list(files, arg = "files")
  assert_list_items(files, FILE_CONTENT_CLASS, arg = "files")
  structure(
    list(
      appdir = appdir,
      subdir = subdir,
      files = files
    ),
    class = APP_INFO_CLASS
  )
}


# =============================================================================
# """
# Load files for a Shiny application.
#
# Parameters
# ----------
# appdir : str
#     Directory containing the application.
#
# destdir : str
#     Destination directory. This is used only to avoid adding shinylive assets when
#     they are in a subdir of the application.
# """
read_app_files <- function(
  appdir,
  destdir
) {
  exclude_names <- c("__pycache__", "venv", ".venv", "rsconnect")
  # exclude_names_map <- setNames(rep(TRUE, length(exclude_names)), exclude_names)
  is_excluded <- function(name) {
    name %in% exclude_names
  }
  # Compare full paths, so that relative and absolute paths (and symlinks like
  # macOS's /var -> /private/var) work together
  appdir_abs <- comparable_path(appdir)
  destdir_abs <- comparable_path(destdir)
  # Only skip `destdir` when it is a subfolder of the app. `export()` rejects
  # an app that is `destdir` or inside it, where every app file would be
  # skipped.
  skip_destdir <- appdir_abs != destdir_abs &&
    fs::path_has_parent(destdir_abs, appdir_abs)

  # Recursively iterate over files in app directory, and collect the files into
  # app_files data structure.

  # Returned from this function
  app_files <- list()
  # Add an app file entry from anywhere in `read_app_files` to avoid handling data from the bottom up
  add_file <- function(name, content, type) {
    app_files[[length(app_files) + 1]] <<-
      file_content_obj(
        name = name,
        content = content,
        type = type
      )
  }

  inspect_dir <- function(curdur) {
    if (!fs::is_dir(curdur)) {
      cli::cli_abort(
        "{.arg curdur} must be an existing directory: {.path {curdur}}"
      )
    }

    is_appdir <- curdur == appdir

    # Check for excluded dirs. The app folder itself is never excluded.
    curdur_basename <- basename(curdur)
    if (!is_appdir && is_excluded(curdur_basename)) {
      return(NULL)
    }

    # If the current directory is inside of the destdir, then do not inspect
    if (
      skip_destdir && fs::path_has_parent(comparable_path(curdur), destdir_abs)
    ) {
      return(NULL)
    }

    # Do not need to worry about names that start with `.` as
    # they are not returned by `fs::dir_walk(all = FALSE)`.
    # `dir()` is 10x faster than `fs::dir_ls()`
    cur_paths <- dir(curdur, full.names = TRUE)
    # Stable sort
    # radix sort only works with utf8, latin1 or bythe character vectors
    # just for the ordering we use utf8
    cur_paths <- cur_paths[order(enc2utf8(cur_paths), method = "radix")]

    cur_paths_basename <- basename(cur_paths)
    # Move `app.R`, `ui.R`, `server.R` to first in list
    first_files <- c("app.R", "ui.R", "server.R")
    # print(list(cur_paths, has_first_files, has_first_files))
    has_first_files <- first_files %in% cur_paths_basename
    is_first_file <- cur_paths_basename %in% first_files
    if (any(is_first_file)) {
      cur_paths <- c(
        # Only first files found
        cur_paths[is_first_file],
        # Other files without first files
        cur_paths[!is_first_file]
      )
    }

    # For each file/dir in this directory...
    Map(
      cur_paths,
      f = function(cur_path) {
        if (fs::is_dir(cur_path)) {
          # Recurse
          inspect_dir(cur_path)
          return(NULL)
        }

        # cur_path is a file!

        cur_basename <- basename(cur_path)
        if (cur_basename == "shinylive.js") {
          cli::cli_warn(c(
            "Warning: Found {.path shinylive.js} in source directory {.path {curdur}}.",
            i = "Are you including a shinylive distribution in your app?"
          ))
        }

        # Get file content
        file_content <- try(brio::read_file(cur_path), silent = TRUE)
        # `brio::read_file()` gives `character(0)` for an empty file, which
        # would be written to app.json as `[]` instead of a string
        if (identical(file_content, character(0))) {
          file_content <- ""
        }
        # Text that is not valid UTF-8 (like latin1) would make app.json
        # invalid, so it is stored as binary
        if (
          !inherits(file_content, "try-error") &&
            all(validUTF8(file_content))
        ) {
          file_type <- "text"
        } else {
          # Try reading as binary
          file_content <- brio::read_file_raw(cur_path)
          file_type <- "binary"
        }

        add_file(
          name = fs::path_rel(cur_path, appdir),
          content = file_content,
          type = file_type
        )
      }
    )
    invisible()
  }

  inspect_dir(appdir)

  app_files
}


# """
# Write index.html, edit/index.html, and app.json for an application in the destdir.
# """
write_app_json <- function(
  app_info,
  destdir,
  template_dir,
  template_params = list(),
  quiet = getOption("shinylive.quiet", FALSE)
) {
  local_quiet(quiet)

  if (!inherits(app_info, APP_INFO_CLASS)) {
    cli::cli_abort("{.arg app_info} must be a {.cls {APP_INFO_CLASS}} object.")
  }
  # stopifnot(fs::dir_exists(destdir))
  if (!fs::dir_exists(template_dir)) {
    cli::cli_abort(
      "{.arg template_dir} must be an existing directory: {.path {template_dir}}"
    )
  }

  app_destdir <- fs::path(destdir, app_info$subdir)

  # For a subdir like a/b/c, this will be ../../../
  subdir_inverse <- paste0(
    rep("..", length(fs::path_split(app_info$subdir)[[1]])),
    collapse = "/"
  )
  if (subdir_inverse != "") {
    # Add trailing slash
    subdir_inverse <- paste0(subdir_inverse, "/")
  }

  # Then iterate over the HTML files in the template directory and interpolate
  # the template parameters.
  template_files <- fs::dir_ls(template_dir, recurse = TRUE, type = "file")

  template_params <- rlang::dots_list(
    # Forced parameters
    REL_PATH = subdir_inverse,
    APP_ENGINE = "r",
    # User parameters
    !!!template_params,
    # Default parameters
    title = "Shiny App",
    .homonyms = "first"
  )

  for (template_file in template_files) {
    dest_file <- fs::path(
      app_destdir,
      fs::path_rel(template_file, template_dir)
    )
    fs::dir_create(fs::path_dir(dest_file))

    if (fs::path_ext(template_file) == "html") {
      file_content <- whisker::whisker.render(
        template = brio::read_file(template_file),
        data = template_params
      )
      brio::write_file(file_content, dest_file)
    } else {
      fs::file_copy(template_file, dest_file, overwrite = TRUE)
    }
  }

  app_json_output_file <- fs::path(app_destdir, "app.json")

  cli_progress_step("Writing {.path {app_json_output_file}}")
  jsonlite::write_json(
    app_info$files,
    path = app_json_output_file,
    auto_unbox = TRUE,
    pretty = FALSE
  )
  cli_progress_done()
  cli_alert_info(
    "Wrote {.path {app_json_output_file}} ({fs::file_info(app_json_output_file)$size[1]} bytes)"
  )

  invisible(app_json_output_file)
}
