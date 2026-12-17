# 2.51 cleanup verification

## December 17, 2026

- The SDK update at `a8387fdd343564c0d5bf6fe6e0b9d9dc666ba551` rejected the previous native callback signatures. After changing the result-type parameter, MSVC 19.52.37029 built the static SDK and the plugin in Debug and Release. CTest passed all four tests in both configurations, including the binary and native binding checks. [SDK 2.51 change](https://github.com/wopss/RED4ext.SDK/pull/241)
- The copied redscript 0.5.32 compiler compiled the 2.51 stack with stock Equipment-EX and with the tracked replacements and migration adapter. Both passes included the public REDscript consumers. The patched pass also included the catalog consumer.
- Verified the archive contents and SHA-256. The extracted installer passed clean install, alpha.1 upgrade, rejection of a modified retired file, recovery after an installation failure, reinstall, and stock restoration.
- Verified the installed build and bridge file hashes and confirmed the former Wardrobe folder contains only its save system script. The in-game check requires a user-launched session. Hosted checks start when the workflow reaches GitHub.

## Release build verification

On the same checkout with MSVC 19.52.37029 and Ninja Multi-Config, the prior Release flags produced a 404,992-byte DLL. The new Release flags, including `/GL` and `/LTCG`, produced a 402,944-byte DLL. Both use the static runtime. Windows DbgHelp reported the same GUID and age for the optimized DLL and its separate PDB. The DLL references the PDB by filename. The ZIP contains the runtime files, and the release workflow keeps the PDB in a separate symbols artifact.
