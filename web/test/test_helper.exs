# Scenarios tagged @real_shelf need a shelf binary: set SHELF_BINARY to run them (CI does).
exclude = if System.get_env("SHELF_BINARY"), do: [], else: [real_shelf: true]
ExUnit.start(exclude: exclude)
