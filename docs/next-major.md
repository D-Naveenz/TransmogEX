# Next major update readiness

- Verify the rebuilt SDK bridge on a disposable migrated save and record the same launch's RED4ext and redscript results. Check catalog IDs and aliases, native handoff counts, Wardrobe edit and cancel, and underwear behavior with the censor setting. Use the [smoke test](testing.md#manual-runtime-smoke-test).
- Cover fresh-game migration and a controller pass through the Inventory and apartment Wardrobe entry points. Record any change to the save, API, or dependency contract in [compatibility](compatibility.md).
- Check the first hosted Windows PR validation and the post-merge version commit and draft. Before publishing the next release, verify the tagged draft ZIP against an extracted stock Equipment-EX fixture and review installation, upgrade, and removal instructions. Follow the [release procedure](deployment.md#release-pipeline).
