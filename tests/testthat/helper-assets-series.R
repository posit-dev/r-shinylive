# Many tests use made-up 0.10.x versions. Pin the default series and fallback
# to 0.10 so these tests keep working when the package moves to a new series.
# Tests that use real downloaded assets must not call this.
local_test_assets_series <- function(env = parent.frame()) {
  local_mocked_bindings(
    SHINYLIVE_ASSETS_VERSION_DEFAULT = "0.10.*",
    SHINYLIVE_ASSETS_VERSION_FALLBACK = "0.10.16",
    .env = env
  )
}
