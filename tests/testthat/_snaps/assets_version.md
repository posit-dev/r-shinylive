# an empty SHINYLIVE_ASSETS_VERSION warns and uses the default

    Code
      version <- assets_version_input(NULL)
    Condition
      Warning:
      The `SHINYLIVE_ASSETS_VERSION` environment variable is empty.
      i Using the default version, "0.10.*". Unset the variable to remove this warning.
      This warning is displayed once per session.

