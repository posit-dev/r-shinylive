# Changelog

## shinylive (development version)

### Bug fixes and minor improvements

- The reusable `deploy-app.yaml` GitHub Actions workflow now installs
  shinylive from CRAN by default (`shinylive-version: shinylive`), and
  its `assets-version` input documents series such as `0.11.*`
  ([\#238](https://github.com/posit-dev/r-shinylive/issues/238)).

- Empty app files are now written to `app.json` with `""` as their
  content, instead of `[]`, so every file’s content is a string
  ([\#232](https://github.com/posit-dev/r-shinylive/issues/232)).

- An empty `SHINYLIVE_ASSETS_VERSION` environment variable now warns
  (once per session) before using the default assets version
  ([\#233](https://github.com/posit-dev/r-shinylive/issues/233)).

- An empty `SHINYLIVE_WASM_PACKAGES` environment variable now turns
  WebAssembly packages off, the same as `"FALSE"`, instead of giving an
  error. Other bad values give a clearer error that names the variable
  ([\#233](https://github.com/posit-dev/r-shinylive/issues/233)). On
  Windows, a variable set to an empty string is removed, so these two
  changes do not apply there.

- A cached WebAssembly package whose binary was deleted from the export
  folder is now downloaded again, instead of being left out while
  `metadata.rds` still lists it
  ([\#234](https://github.com/posit-dev/r-shinylive/issues/234)).

## shinylive 0.6.0

### New features

- Shinylive web assets are no longer pinned to one version per shinylive
  release, so you no longer need a new version of shinylive to use a new
  assets release. By default, the newest release in the `0.11.*` series
  is used. A new series, like `0.12.*`, is only used by default after a
  shinylive update. GitHub is checked for new releases at most once a
  day (once an hour after a failed check). Offline, the newest
  downloaded matching version is used. If downloading a newer version
  fails, later Quarto commands (and py-shinylive, which shares the
  assets cache) keep using the version already downloaded for the whole
  render ([\#223](https://github.com/posit-dev/r-shinylive/issues/223)).

- The Quarto extension’s `info` command now downloads the assets it
  reports.

- [`assets_cleanup()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  gains a `keep` argument that takes exact versions and series. By
  default, it keeps the newest downloaded version of the default series
  and of `SHINYLIVE_ASSETS_VERSION`. It also removes temporary files
  left by interrupted downloads.

- `assets_download(version=)`, `assets_ensure(version=)`,
  `export(assets_version=)`, and the `SHINYLIVE_ASSETS_VERSION`
  environment variable now accept an exact version (`"0.11.0"`), a
  series (`"0.11.*"`), or `"latest"` (or `"*"`) for the newest release.
  Pin an exact version for builds that must repeat exactly, such as
  in CI. An empty `SHINYLIVE_ASSETS_VERSION` is now treated as unset.

- [`assets_info()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  shows the default series and when GitHub was last checked.

- [`assets_version()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  can now return different values over time, and may use the network or
  download assets.

### Bug fixes and minor improvements

- The default Shinylive assets series is now
  [`0.11.*`](https://github.com/posit-dev/shinylive/releases/tag/v0.11.0),
  which bundles Shiny for Python
  [v1.9.0](https://github.com/posit-dev/py-shiny/releases/tag/v1.9.0) on
  Pyodide 314.0.7 (Python 3.14), and webR
  [v0.6.0](https://github.com/r-wasm/webr/releases/tag/v0.6.0).

- An assets series or `"latest"` with no known match is now an error,
  except that the default series falls back to `"0.11.0"`. Use an exact
  version, like `"0.11.0"`, to skip the GitHub check
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- After a failed GitHub check, an assets series or `"latest"` always
  warns, even when a matching version is known. The warning says when
  the check failed and when GitHub is checked again
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- The GitHub check for new assets releases gives up after a few seconds
  when GitHub can’t be reached, and fails right away when GitHub limits
  requests instead of waiting for the limit to reset
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- An assets download that gets no data for 60 seconds now fails instead
  of hanging
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- When the fallback assets download also fails, the error now says why
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- A bad `SHINYLIVE_ASSETS_VERSION` now gives an error that names the
  environment variable, also in
  [`assets_cleanup()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- The Quarto extension’s `app-resources` command checks app file paths
  by their parts (so `..foo.R` is allowed and `C:/x.R` or `~/x.R` are
  not), and errors on binary files that can’t be decoded instead of
  skipping them
  ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).

- [`assets_cleanup()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  is no longer broken by stray `shinylive-*` files or folders in the
  assets cache
  ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).

- `assets_dir(dir=)` now uses `dir` instead of the default cache
  ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).

- `assets_download(url=)`, such as for a mirror, no longer contacts
  GitHub. The version comes from `versions.json` and the downloaded
  assets, and the tarball is downloaded from `url`. For a series or
  `"latest"`, the tarball may hold any matching version
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- [`assets_ensure()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  shows the cache folder it creates
  ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  `assets_ensure(dir=)` now uses `dir` instead of the default cache
  ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)), and
  `assets_ensure(url=)` no longer contacts GitHub, like
  `assets_download(url=)`
  ([\#225](https://github.com/posit-dev/r-shinylive/issues/225)).

- [`assets_info()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  works when no assets are installed, and is no longer broken by stray
  `shinylive-*` files or folders in the assets cache
  ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).

- [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md):

  - [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
    and the Quarto extension now pick WebAssembly package binaries for
    the R version of webR in the assets being used. Before, a different
    `assets_version` could bundle binaries that webR can’t load. Cached
    binaries from another R version are deleted and downloaded again
    ([\#209](https://github.com/posit-dev/r-shinylive/issues/209)).
  - No longer downloads the unrelated CRAN package `webr` when an app
    calls the `webr` package built into webR, such as `webr::install()`.
    The CRAN package made exported apps much slower to load and could
    never be loaded in Shinylive anyway. If your app needs functions
    from the CRAN `webr` package, copy them into your app’s code
    ([\#206](https://github.com/posit-dev/r-shinylive/issues/206)).
  - Exporting into the app folder (`export(".", ".")`) or into a folder
    that holds the app (`export("myapp", ".")`) is now an error instead
    of giving an empty `app.json`. Keep the app and the export in
    separate folders, like `export("myapp", "site")`
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  - An app folder named `venv` or `rsconnect`, and a mix of relative and
    absolute paths, no longer give an empty or wrong `app.json`. Paths
    are compared without case on Windows and macOS
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  - `subdir` can no longer point outside `destdir`, and `subdir = "."`
    is the same as no `subdir`
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  - App text files that are not valid UTF-8 are stored as binary, so
    `app.json` stays valid JSON
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  - Re-exporting with a custom template that has non-HTML files now
    works
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  - The message about differing asset copies respects `quiet = TRUE`
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  - `max_filesize` (and `SHINYLIVE_DEFAULT_MAX_FILESIZE`) accepts
    `"Inf"`, `"NA"`, and `"-1"` to turn the limit off. Values that can’t
    be parsed, like `""`, now warn and use the default instead of
    turning the limit off
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).
  - A package left out for being larger than `max_filesize` is
    downloaded again once the limit allows its size, and the warning
    shows on every export while it is left out. A cached package larger
    than a new, smaller limit is now left out too, or is an error when
    the limit is set
    ([\#216](https://github.com/posit-dev/r-shinylive/issues/216)).

## shinylive 0.5.0

CRAN release: 2026-06-08

### Bug fixes and minor improvements

- Updated the default shinylive assets to
  [v0.10.12](https://github.com/posit-dev/shinylive/releases/tag/v0.10.12),
  which upgrades the bundled webR to
  [v0.6.0](https://github.com/r-wasm/webr/releases/tag/v0.6.0)
  ([\#193](https://github.com/posit-dev/r-shinylive/issues/193),
  [\#195](https://github.com/posit-dev/r-shinylive/issues/195)).

- WebAssembly package binaries cached during
  [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
  are now replaced once the WebAssembly repository catches up to the
  locally installed version. Previously, a binary downloaded while the
  repository lagged behind was never refreshed
  ([\#194](https://github.com/posit-dev/r-shinylive/issues/194)).

## shinylive 0.4.1

CRAN release: 2026-04-07

### Bug fixes

- Fixed CRAN policy violation where tests could create the shinylive
  assets cache directory (`~/.cache/shinylive` or
  `~/Library/Caches/shinylive` on macOS). Tests that interact with the
  cache are now skipped on CRAN, and `assets_cache_dir()` includes a
  runtime guard that errors if called during CRAN testing
  ([\#185](https://github.com/posit-dev/r-shinylive/issues/185),
  [\#186](https://github.com/posit-dev/r-shinylive/issues/186)).

## shinylive 0.4.0

CRAN release: 2026-03-31

### Lifecycle changes

- `export(verbose=)` now signals its deprecation warning using
  [`lifecycle::deprecate_warn()`](https://lifecycle.r-lib.org/reference/deprecate_soft.html).
  `verbose` was soft-deprecated in shinylive 0.2.0 in favor of `quiet`
  ([\#182](https://github.com/posit-dev/r-shinylive/issues/182)).

### New features

- [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
  now displays [cli](https://cli.r-lib.org) progress bars when
  downloading WebAssembly packages
  ([\#169](https://github.com/posit-dev/r-shinylive/issues/169)).

### Bug fixes and minor improvements

- Updated default shinylive assets to
  [v0.10.8](https://github.com/posit-dev/shinylive/releases/tag/v0.10.8)
  ([\#165](https://github.com/posit-dev/r-shinylive/issues/165),
  [\#166](https://github.com/posit-dev/r-shinylive/issues/166),
  [\#177](https://github.com/posit-dev/r-shinylive/issues/177)).

- [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
  no longer produces an encoding error when exporting certain apps
  ([\#118](https://github.com/posit-dev/r-shinylive/issues/118),
  [\#172](https://github.com/posit-dev/r-shinylive/issues/172)), now
  uses HTTPS when downloading WebAssembly packages
  ([\#171](https://github.com/posit-dev/r-shinylive/issues/171)), and no
  longer warns when an app has zero package dependencies
  ([\#172](https://github.com/posit-dev/r-shinylive/issues/172)).

## shinylive 0.3.0

CRAN release: 2024-11-12

- Updated default shinylive assets to
  [v0.9.1](https://github.com/posit-dev/shinylive/releases/tag/v0.9.1).
  ([\#120](https://github.com/posit-dev/r-shinylive/issues/120),
  [\#129](https://github.com/posit-dev/r-shinylive/issues/129),
  [\#135](https://github.com/posit-dev/r-shinylive/issues/135))

- Resources are now built relative to Quarto project root.
  ([\#130](https://github.com/posit-dev/r-shinylive/issues/130))

- In CI and other automated workflow settings the
  `SHINYLIVE_WASM_PACKAGES` environment variable can now be used to
  control whether WebAssembly R package binaries are bundled with the
  exported shinylive app, in addition to the `wasm_packages` argument of
  the
  [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
  function.
  ([\#116](https://github.com/posit-dev/r-shinylive/issues/116))

- shinylive now avoids bundling WebAssembly R package dependencies
  listed only in the `LinkingTo` section of required packages. With this
  change dependencies that are only required at build time are no longer
  included as part of the exported WebAssembly asset bundle. This
  reduces the total static asset size and improves the loading time of
  affected shinylive apps.
  ([\#115](https://github.com/posit-dev/r-shinylive/issues/115))

- shinylive now supports adding files in virtual subdirectories in
  `shinylive-r` apps embedded in Quarto documents. For example,
  `## file: R/load_data.R` in a `shinylive-r` chunk followed by the
  `load_data.R` code will create a file `load_data.R` in the `R`
  subdirectory of the exported app.
  ([\#119](https://github.com/posit-dev/r-shinylive/issues/119))

## shinylive 0.2.0

CRAN release: 2024-07-19

- shinylive now uses [shinylive web assets
  v0.5.0](https://github.com/posit-dev/shinylive/releases/tag/v0.5.0) by
  default, which bundles webR 0.4.0 with R 4.4.1. This update brings
  improved keyboard shortcuts for R users in the Shinylive editor, the
  ability to export a custom library of R packages with the exported
  app, and a few improvements to the Quarto integration.
  ([\#108](https://github.com/posit-dev/r-shinylive/issues/108))

- [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
  gains an `assets_version` argument to choose the version of the
  Shinylive web assets to be used with the exported app. This is
  primarily useful for testing new versions of the Shinylive assets
  before they’re officially released via a package update. In CI and
  other automated workflow settings, the `SHINYLIVE_ASSETS_VERSION`
  environment variable can be used to set the assets version.
  ([\#91](https://github.com/posit-dev/r-shinylive/issues/91))

- [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
  gains `template_params` and `template_dir` arguments to control the
  template HTML files used in the export, allowing users to partially or
  completely customize the exported HTML. The export template is
  provided by the shinylive assets and may change from
  release-to-release. Use
  [`assets_info()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  to locate installed shinylive assets; the template files for a given
  release are in the `export_template` directory of the release.
  ([\#96](https://github.com/posit-dev/r-shinylive/issues/96))

  - `template_params` takes a list of parameters to be interpolated into
    the template. The default template include `title` (the title for
    the page with the exported app), `include_in_head` (HTML added to
    the `<head>` of the page), and `include_before_body` (HTML added
    just after `<body>`) and `include_after_body` (HTML added just
    before `</body>`).
  - `template_dir` is the directory containing the template files. The
    default is the `export_template` directory of the shinylive assets
    being used for the export. Use
    [`assets_info()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
    to locate installed shinylive assets where you can find the default
    template files.

- shinylive now uses [cli](https://cli.r-lib.org) for console printing.
  Console output can be suppressed via the global R option by calling
  `options(shinylive.quiet = TRUE)`.
  ([\#104](https://github.com/posit-dev/r-shinylive/issues/104))

- [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md)
  and
  [`assets_info()`](https://posit-dev.github.io/r-shinylive/dev/reference/assets.md)
  gain a `quiet` argument. In
  [`export()`](https://posit-dev.github.io/r-shinylive/dev/reference/export.md),
  `quiet` replaces the now-deprecated `verbose` option, which continues
  to work with a warning.
  ([\#104](https://github.com/posit-dev/r-shinylive/issues/104))

## shinylive 0.1.1

CRAN release: 2023-12-04

- Bump shinylive assets dependency to 0.2.3.
  ([\#38](https://github.com/posit-dev/r-shinylive/issues/38))

- Use [httpuv](https://rstudio.github.io/httpuv/) to serve static folder
  instead of plumber.
  ([\#40](https://github.com/posit-dev/r-shinylive/issues/40))

- Use [httr2](https://httr2.r-lib.org) to download assets from GitHub
  releases. ([@dgkf](https://github.com/dgkf)
  [\#30](https://github.com/posit-dev/r-shinylive/issues/30),
  [\#39](https://github.com/posit-dev/r-shinylive/issues/39))

## shinylive 0.1.0

CRAN release: 2023-10-11

- Initial CRAN submission.
