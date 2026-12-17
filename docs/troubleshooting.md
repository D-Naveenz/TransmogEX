# Troubleshooting

## Follow a catalog transaction

Read the active launch's `red4ext/logs/transmogex-*.log` to diagnose a catalog load. The `session` number groups events until the next session starts. `session_ready` includes save-format and game version numbers when the engine calls `OnRestored`. This callback does not supply the selected save slot. `catalog_state` reports migration and initialization flags, followed by the compatibility module and bridge checks. Search by `preset_tx` to follow an attempted conversion or restore from begin through backup verification and commit. `catalog_written` reports the previous and new record counts. Counts and backup paths are logged without outfit names, item contents, or credentials.

## Isolate wardrobe UI crashes

With the game closed, use the compatibility deployer with `-StockTest` to restore both verified Equipment-EX scripts and archive the TransmogEX entry points. Use a disposable save to compare the same wardrobe action. Exit the game and deploy again without `-StockTest` to restore the development build.
