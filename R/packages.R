SHINYLIVE_DEFAULT_MAX_FILESIZE <- "100MB"
SHINYLIVE_WASM_PACKAGES <- TRUE
# Packages built into webR that are never downloaded, even when the app calls
# them or `SHINYLIVE_DOWNLOAD_WASM_CORE_PACKAGES` lists them. webR's own `webr`
# package (`webr::install()`, `webr::mount()`) is loaded before the app runs,
# so the unrelated CRAN package of the same name could never be loaded.
WEBR_BUILTIN_PKGS <- c("webr")

# Sys env maximum filesize for asset bundling
sys_env_max_filesize <- function() {
  max_fs_env <- Sys.getenv("SHINYLIVE_DEFAULT_MAX_FILESIZE")
  if (max_fs_env == "") NULL else max_fs_env
}

sys_env_wasm_packages <- function() {
  pkgs_env <- Sys.getenv("SHINYLIVE_WASM_PACKAGES", SHINYLIVE_WASM_PACKAGES)
  value <- pkgs_env
  # An empty value turns packages off, like "FALSE". The default is only used
  # when the variable is not set at all.
  if (!nzchar(pkgs_env)) {
    pkgs_env <- "FALSE"
  }
  pkgs_env <- switch(pkgs_env, "1" = TRUE, "0" = FALSE, pkgs_env)
  wasm_packages <- as.logical(pkgs_env)
  if (is.na(wasm_packages)) {
    cli::cli_abort(c(
      "Could not parse the {.envvar SHINYLIVE_WASM_PACKAGES} environment variable: {.val {value}}.",
      i = "Use {.val TRUE} or {.val 1} to include packages, {.val FALSE}, {.val 0}, or an empty value to leave them out, or unset it to use the default ({.val {SHINYLIVE_WASM_PACKAGES}})."
    ))
  }
  wasm_packages
}

# Parse a maximum file size into `fs::fs_bytes()`. `NA`, `Inf`, and negative
# numbers turn the limit off (`Inf`); they may also be given as strings, since
# values from environment variables are always strings.
parse_max_filesize <- function(x, call = rlang::caller_env()) {
  if (length(x) != 1 || !(is.character(x) || is.numeric(x) || is.logical(x))) {
    cli::cli_abort(
      "{.arg max_filesize} must be a single number or string, not {.obj_type_friendly {x}}.",
      call = call
    )
  }
  if (is.na(x)) {
    return(fs::fs_bytes(Inf))
  }
  if (is.character(x)) {
    x <- trimws(x)
    if (toupper(x) %in% c("NA", "INF")) {
      return(fs::fs_bytes(Inf))
    }
    x_num <- suppressWarnings(as.numeric(x))
    if (!is.na(x_num)) {
      x <- x_num
    }
  }
  if (is.numeric(x) && x < 0) {
    return(fs::fs_bytes(Inf))
  }

  bytes <- fs::fs_bytes(x)
  if (is.na(bytes)) {
    cli::cli_warn(c(
      "!" = "Could not parse `max_filesize` value: {.code {x}}",
      "i" = "Setting to {.code {SHINYLIVE_DEFAULT_MAX_FILESIZE}}"
    ))
    bytes <- fs::fs_bytes(SHINYLIVE_DEFAULT_MAX_FILESIZE)
  }
  bytes
}

# Resolve package list, dependencies listed in Depends and Imports
resolve_dependencies <- function(pkgs, local = TRUE) {
  pkg_refs <- if (local) {
    refs <- find.package(pkgs, lib.loc = NULL, quiet = FALSE, !is_quiet())
    glue::glue("local::{refs}")
  } else {
    pkgs
  }
  wasm_config <- list(
    platforms = "source",
    dependencies = list(c("Depends", "Imports"), c("Depends", "Imports"))
  )
  inst <- pkgdepends::new_pkg_deps(pkg_refs, config = wasm_config)
  inst$resolve()
  unique(inst$get_resolution()$package)
}

check_repo_pkg_version <- function(desc, ver, pkg) {
  # Show a warning if packages major.minor versions differ
  # We don't worry too much about patch, since webR versions of packages may be
  # patched at the repo for compatibility with Emscripten
  inst_ver <- package_version(desc$Version)
  repo_ver <- package_version(ver)
  if (inst_ver$major != repo_ver$major || inst_ver$minor != repo_ver$minor) {
    cli_alert_warning(
      "{.pkg {pkg_wrap(pkg)}} [{cli::col_red(ver)}] does not match local version {desc$Version}"
    )
    cli::cli_warn(c(
      "Package version mismatch for {.pkg {pkg}}, ensure the versions below are compatible.",
      "!" = "Installed version: {desc$Version}, WebAssembly version: {ver}.",
      "i" = "Install a package version matching the WebAssembly version to silence this error."
    ))
  } else if (!is_quiet()) {
    cli_alert_success("{.pkg {pkg_wrap(pkg)}} [{ver}]")
  }
}

# URL of the folder of Wasm binaries built for the major.minor of `r_version`
wasm_contrib_url <- function(repo, r_version) {
  r_short <- gsub("\\.[^.]+$", "", r_version)
  glue::glue("{repo}/bin/emscripten/contrib/{r_short}")
}

get_wasm_assets <- function(desc, repo, r_version) {
  pkg <- desc$Package
  contrib <- wasm_contrib_url(repo, r_version)

  # Cache the repository index in a persistent per-user cache (default 1h TTL)
  # so repeated lookups across renders avoid re-downloading the PACKAGES index.
  # Skipped under CRAN testing so we never write to the user cache dir (#186).
  cache_user_dir <- !cran_is_testing()
  if (cache_user_dir) {
    # Required: available.packages(cache_user_dir = TRUE) errors if dir is absent.
    fs::dir_create(tools::R_user_dir("base", "cache"))
  }
  info <- utils::available.packages(
    contriburl = contrib,
    cache_user_dir = cache_user_dir
  )

  if (!pkg %in% rownames(info)) {
    cli_alert_danger(
      "{.pkg {pkg_wrap(pkg)}} not available in Wasm binary repository: {.url {repo}}"
    )
    cli::cli_warn(
      "Can't find {.pkg {pkg}} in Wasm binary repository: {.url {repo}}"
    )
    return(list())
  }

  ver <- info[pkg, "Version", drop = TRUE]
  check_repo_pkg_version(desc, ver, pkg)

  list(
    list(
      filename = glue::glue("{pkg}_{ver}.tgz"),
      url = glue::glue("{contrib}/{pkg}_{ver}.tgz"),
      version = ver
    )
  )
}

get_github_wasm_assets <- function(desc) {
  pkg <- desc$Package
  user <- desc$RemoteUsername
  repo <- desc$RemoteRepo
  ref <- desc$RemoteRef

  # Find a release for installed package's RemoteRef
  tags <- tryCatch(
    gh::gh(
      "/repos/{user}/{repo}/releases/tags/{ref}",
      user = user,
      repo = repo,
      ref = ref
    ),
    error = function(err) {
      cli::cli_abort(
        c(
          "Can't find GitHub release for github::{user}/{repo}@{ref}",
          "!" = "Ensure a GitHub release exists for the package repository reference: {.val {ref}}.",
          "i" = "Alternatively, install a CRAN version of this package to use the default Wasm binary repository."
        ),
        parent = err
      )
    }
  )

  # Find GH release asset URLs for R library VFS image
  library_data <- Filter(
    function(item) {
      grepl("library.data", item$name, fixed = TRUE)
    },
    tags$assets
  )
  library_metadata <- Filter(
    function(item) {
      item$name == "library.js.metadata"
    },
    tags$assets
  )

  if (length(library_data) == 0 || length(library_metadata) == 0) {
    # We are stricter here than with CRAN-like repositories, the asset bundle
    # `RemoteRef` must match exactly. This allows for the use of development
    # versions of packages through the GitHub pre-releases feature.
    cli::cli_abort(c(
      "Can't find WebAssembly binary assets for github::{user}/{repo}@{ref}",
      "!" = "Ensure WebAssembly binary assets are associated with the GitHub release {.val {ref}}.",
      "i" = "WebAssembly binary assets can be built on release using GitHub Actions: {.url https://github.com/r-wasm/actions}",
      "i" = "Alternatively, install a CRAN version of this package to use the default Wasm binary repository."
    ))
  }

  list(
    list(
      filename = library_data[[1]]$name,
      url = library_data[[1]]$browser_download_url
    ),
    list(
      filename = library_metadata[[1]]$name,
      url = library_metadata[[1]]$browser_download_url
    )
  )
}

# Build the stored cache ref from the version actually resolved in the Wasm
# binary repository (CRAN-like and Bioconductor are keyed purely by version).
repo_ref <- function(desc, repo, ver) {
  pkg <- desc$Package
  if (grepl("Bioconductor", repo)) {
    glue::glue("bioc::{pkg}@{ver}")
  } else {
    glue::glue("{pkg}@{ver}")
  }
}

# Lookup URL and metadata for Wasm binary package
prepare_wasm_metadata <- function(pkg, metadata, r_version) {
  desc <- suppressWarnings(utils::packageDescription(pkg))
  if (!is.list(desc) || length(desc) == 0) {
    cli::cli_abort(c(
      "Can't find package {.pkg {pkg}} in your local R library.",
      "!" = "All app dependencies must be installed locally so {.pkg shinylive} can determine their version and repository.",
      "i" = "Install {.pkg {pkg}} locally (for example, {.code install.packages(\"{pkg}\")}) and try again."
    ))
  }
  repo <- desc$Repository
  prev_ref <- metadata$ref
  prev_cached <- metadata$cached
  metadata$name <- pkg
  metadata$version <- desc$Version

  # Skip base R packages
  if (!is.null(desc$Priority) && desc$Priority == "base") {
    metadata$ref <- glue::glue("{metadata$name}@{metadata$version}")
    metadata$type <- "base"
    metadata$cached <- prev_cached <- TRUE
    cli_alert(
      "{pkg_wrap(metadata$name)} [{metadata$version}] skipping base R package"
    )
    return(metadata)
  }

  # The "desired" ref is derived from the locally installed package; the ref
  # we *store* reflects the version actually downloaded from the Wasm repo.
  is_github <- !is.null(desc$RemoteType) && desc$RemoteType == "github"
  is_runiverse <- !is_github &&
    !is.null(repo) &&
    grepl("r-universe\\.dev$", repo)
  if (is_github) {
    user <- desc$RemoteUsername
    repo <- desc$RemoteRepo
    sha <- desc$RemoteSha
    desired_ref <- glue::glue("github::{user}/{repo}@{sha}")
  } else if (is.null(repo) || repo == "CRAN") {
    repo <- "CRAN"
    desired_ref <- glue::glue("{metadata$name}@{metadata$version}")
  } else if (grepl("Bioconductor", repo)) {
    desired_ref <- glue::glue("bioc::{metadata$name}@{metadata$version}")
  } else if (is_runiverse) {
    desired_ref <- glue::glue("{repo}::{metadata$name}@{desc$RemoteSha}")
  } else {
    desired_ref <- glue::glue("{metadata$name}@{metadata$version}")
  }

  # Cache is valid only if it was previously cached against the same desired ref.
  # A missing/NA stored ref is treated as a miss so we retry.
  cache_valid <- !is.null(prev_cached) &&
    prev_cached &&
    !is.null(prev_ref) &&
    !is.na(prev_ref) &&
    prev_ref == desired_ref

  if (!cache_valid) {
    # Cache miss: discover Wasm binary URLs and reconcile on-disk binaries
    metadata$cached <- FALSE
    if (is_github) {
      metadata$assets <- get_github_wasm_assets(desc)
      metadata$type <- "library"
      metadata$ref <- desired_ref
    } else {
      if (is_runiverse) {
        metadata$assets <- get_wasm_assets(
          desc,
          repo = desc$Repository,
          r_version = r_version
        )
      } else if (grepl("Bioconductor", repo)) {
        # Use r-universe for Bioconductor packages
        metadata$assets <- get_wasm_assets(
          desc,
          repo = "https://bioc.r-universe.dev",
          r_version = r_version
        )
      } else {
        # Fallback to repo.r-wasm.org lookup for CRAN and anything else
        metadata$assets <- get_wasm_assets(
          desc,
          repo = "https://repo.r-wasm.org",
          r_version = r_version
        )
      }
      metadata$type <- "package"

      # Store the ref of the version actually resolved in the repo, so the cache
      # self-invalidates once the repo catches up to the desired local version.
      if (
        length(metadata$assets) > 0 && !is.null(metadata$assets[[1]]$version)
      ) {
        metadata$ref <- if (is_runiverse) {
          desired_ref
        } else {
          repo_ref(desc, repo, metadata$assets[[1]]$version)
        }
      } else {
        metadata$ref <- NA_character_
      }
    }
  } else {
    # Cache hit: keep the downloaded version.
    metadata$ref <- prev_ref
  }

  metadata
}

# Dev usage:
# withr::with_envvar(list(SHINYLIVE_DOWNLOAD_WASM_CORE_PACKAGES = "bslib"), {CODE})
env_download_wasm_core_packages <- function() {
  pkgs <- Sys.getenv("SHINYLIVE_DOWNLOAD_WASM_CORE_PACKAGES", "")

  if (!nzchar(pkgs)) {
    return()
  }

  strsplit(pkgs, "\\s*[ ,\n]\\s*")[[1]]
}

download_wasm_packages <- function(
  appdir,
  destdir,
  package_cache,
  max_filesize,
  r_version
) {
  max_filesize_missing <- is.null(sys_env_max_filesize()) &&
    is.null(max_filesize)
  max_filesize_cli_fn <- if (max_filesize_missing) {
    cli::cli_warn
  } else {
    cli::cli_abort
  }

  max_filesize <- parse_max_filesize(
    max_filesize %||%
      sys_env_max_filesize() %||%
      SHINYLIVE_DEFAULT_MAX_FILESIZE
  )

  # Leave out a package with a file over `max_filesize`. The warning or error
  # comes first, so an error leaves the files and `metadata.rds` as they were.
  drop_too_large <- function(meta, pkg, pkg_subdir, size) {
    # Read the size before its file is deleted below
    size <- as.numeric(size)
    max_filesize_cli_fn(c(
      "!" = "The file size of package {.pkg {pkg}} is larger than the maximum allowed file size of {.strong {max_filesize}}.",
      "!" = "This package will not be included as part of the WebAssembly asset bundle.",
      "i" = "Set the maximum allowed size to {.code -1}, {.code Inf}, or {.code NA} to disable this check.",
      "i" = if (max_filesize_missing) {
        "Explicitly set the maximum allowed size to treat this as an error."
      } else {
        NULL
      }
    ))
    if (fs::dir_exists(pkg_subdir)) {
      fs::dir_delete(pkg_subdir)
    }
    meta$assets <- list()
    meta$path <- NULL
    # Kept so that a later export tries again once the limit allows this size
    meta$dropped_size <- size
    meta
  }

  # Core packages in base webR image that we don't need to download
  shiny_pkgs <- c("shiny", "bslib", "renv")
  shiny_pkgs <- resolve_dependencies(shiny_pkgs, local = FALSE)

  # If a package appears in the download core allow list,
  # we remove it from the internal list of packages to skip downloading
  pkgs_download_core <- env_download_wasm_core_packages()
  if (length(pkgs_download_core) > 0) {
    shiny_pkgs <- setdiff(shiny_pkgs, pkgs_download_core)
  }
  # Added after the allow list above, so it can't opt these back in
  shiny_pkgs <- union(shiny_pkgs, WEBR_BUILTIN_PKGS)

  # App dependencies, ignoring base webR + shiny packages
  pkgs_app <- unique(renv::dependencies(appdir, quiet = is_quiet())$Package)
  pkgs_app <- setdiff(pkgs_app, shiny_pkgs)
  has_dependencies <- length(pkgs_app) > 0

  # Create empty R packages directory in app assets if not already there
  pkg_dir <- fs::path(destdir, "shinylive", "webr", "packages")
  fs::dir_create(pkg_dir, recurse = TRUE)

  # Load existing metadata from disk, from a previously deployed app
  metadata_file <- fs::path(
    destdir,
    "shinylive",
    "webr",
    "packages",
    "metadata.rds"
  )
  prev_metadata <- if (package_cache && fs::file_exists(metadata_file)) {
    readRDS(metadata_file)
  } else {
    list()
  }
  prev_metadata <- drop_other_r_version(prev_metadata, pkg_dir, r_version)

  if (has_dependencies) {
    pkgs_app <- resolve_dependencies(pkgs_app)
    pkgs_app <- setdiff(pkgs_app, shiny_pkgs)
    names(pkgs_app) <- pkgs_app
  }

  if (!is_quiet()) {
    withr::local_options(cli.progress_show_after = 1)
    cli::cli_progress_bar(
      format = "{cli::pb_spin} Downloading R packages {cli::pb_bar} {cli::pb_current}/{cli::pb_total} | ETA: {cli::pb_eta} | {.pkg {pkg}}",
      format_done = "{cli::col_green(cli::symbol$tick)} Downloaded WASM binaries for {cli::pb_total} packages [{cli::pb_elapsed}]",
      total = length(pkgs_app),
      auto_terminate = FALSE,
      clear = FALSE
    )
  }

  # Loop over packages and download them if not cached
  cur_metadata <- vector("list", length(pkgs_app))
  names(cur_metadata) <- names(pkgs_app)
  if (has_dependencies) {
    withr::local_options(
      ".shinylive.pkg_field_size" = max(c(0, nchar(pkgs_app)))
    )
  }

  for (i in seq_along(pkgs_app)) {
    pkg <- pkgs_app[i]

    if (!is_quiet()) {
      cli::cli_progress_update()
    }

    pkg_subdir <- fs::path(pkg_dir, pkg)
    fs::dir_create(pkg_subdir, recurse = TRUE)

    prev_meta <- if (pkg %in% names(prev_metadata)) {
      prev_metadata[[pkg]]
    } else {
      list()
    }
    # A package dropped for its size is downloaded again once it fits
    if (isTRUE(prev_meta$dropped_size <= max_filesize)) {
      prev_meta$cached <- FALSE
    }
    # A cached package whose binary was deleted is downloaded again
    prev_files <- vapply(
      prev_meta$assets %||% list(),
      function(asset) asset$filename,
      character(1)
    )
    if (!all(fs::file_exists(fs::path(pkg_subdir, prev_files)))) {
      prev_meta$cached <- FALSE
    }
    # Create package ref and lookup download URLs
    meta <- prepare_wasm_metadata(pkg, prev_meta, r_version)
    meta[["_webr_r_version"]] <- r_version

    if (meta$cached) {
      if (!is.null(meta$dropped_size)) {
        # Still too large for the limit, so say so again
        meta <- drop_too_large(meta, pkg, pkg_subdir, meta$dropped_size)
      } else {
        # The limit may be smaller than when these files were downloaded
        paths <- fs::path(
          pkg_subdir,
          vapply(meta$assets, function(asset) asset$filename, character(1))
        )
        sizes <- fs::file_size(paths[fs::file_exists(paths)])
        if (any(sizes > max_filesize)) {
          meta <- drop_too_large(meta, pkg, pkg_subdir, max(sizes))
        }
      }
    } else {
      meta$dropped_size <- NULL
      wanted <- vapply(
        meta$assets,
        function(asset) asset$filename,
        character(1)
      )

      # Remove stale binaries no longer wanted (e.g. an old package version).
      if (length(meta$assets) > 0 && fs::dir_exists(pkg_subdir)) {
        existing <- fs::dir_ls(pkg_subdir, type = "file")
        stale <- existing[!(fs::path_file(existing) %in% wanted)]
        if (length(stale) > 0) {
          fs::file_delete(stale)
        }
      }

      # Download Wasm binaries and copy to static assets dir
      meta$cached <- TRUE
      meta$path <- NULL
      for (file in meta$assets) {
        path <- fs::path(pkg_subdir, file$filename)

        # Skip the download if we already have this exact binary.
        if (!fs::file_exists(path)) {
          utils::download.file(file$url, path, mode = "wb", quiet = TRUE)
        }

        # Disallow this package if an asset is too large
        if (fs::file_size(path) > max_filesize) {
          meta <- drop_too_large(meta, pkg, pkg_subdir, fs::file_size(path))
          break
        }
      }

      if (length(meta$assets) > 0) {
        meta$path <- glue::glue("packages/{pkg}/{meta$assets[[1]]$filename}")
      }
    }

    cur_metadata[[i]] <- meta
  }

  if (!is_quiet()) {
    cli::cli_progress_done()
  }

  # Merge metadata to protect previous cache
  pkgs <- unique(c(names(prev_metadata), names(cur_metadata)))
  metadata <- Map(
    function(a, b) if (is.null(b)) a else b,
    prev_metadata[pkgs],
    cur_metadata[pkgs]
  )
  names(metadata) <- pkgs

  # Remove base packages from caching and metadata
  metadata <- Filter(function(item) item$type != "base", metadata)

  cli_progress_step("Writing app metadata to {.path {metadata_file}}")
  saveRDS(metadata, metadata_file)
  cli_progress_done()
  cli_alert_info(
    "Wrote {.path {metadata_file}} ({fs::file_info(metadata_file)$size[1]} bytes)"
  )

  invisible(metadata_file)
}

# Binaries built for another R version can't load in this webR, even when their
# file name matches. Forget them and delete them from disk. Entries without
# `_webr_r_version` come from older shinylive versions and are dropped too.
#
# The full R version is compared on purpose, even though binaries are grouped by
# major.minor (see `wasm_contrib_url()`). A patch bump such as 4.6.0 -> 4.6.1
# re-downloads everything. That costs a little time but keeps the check simple.
drop_other_r_version <- function(metadata, pkg_dir, r_version) {
  if (length(metadata) == 0) {
    return(metadata)
  }
  keep <- vapply(
    metadata,
    function(item) identical(item[["_webr_r_version"]], r_version),
    logical(1)
  )
  drop <- names(metadata)[!keep]
  drop_dirs <- fs::path(pkg_dir, drop)
  fs::dir_delete(drop_dirs[fs::dir_exists(drop_dirs)])
  metadata[keep]
}

pkg_wrap <- function(x) {
  width <- getOption(".shinylive.pkg_field_size", 20)
  cli::ansi_align(x, width = width, align = "left")
}
