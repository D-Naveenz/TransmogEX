#include "Wardrobe/PresetCatalog.hpp"

#include <chrono>
#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>

using namespace TransmogEX::Wardrobe;

namespace
{
void Require(bool condition, const char* message)
{
    if (!condition)
        throw std::runtime_error(message);
}

struct TestDirectory
{
    explicit TestDirectory(const std::filesystem::path& base)
    {
        path = base;
        path += std::to_string(std::chrono::steady_clock::now().time_since_epoch().count());
        if (!std::filesystem::create_directory(path))
            throw std::runtime_error("could not create test directory");
    }

    ~TestDirectory()
    {
        std::error_code error;
        std::filesystem::remove(path / "outfits.txex", error);
        std::filesystem::remove(path / "partial.txex", error);
        std::filesystem::remove(path / "uninstall.txex", error);
        std::filesystem::remove(path / "other-save.txex", error);
        std::filesystem::remove(path / "legacy.txex", error);
        std::filesystem::remove(path, error);
    }

    std::filesystem::path path;
};
}

int main(int argc, char** argv)
{
    if (argc != 2)
        return 1;
    try
    {
        Require(IsValidModId("TXEX9") && IsValidModId("A"), "valid Mod ID rejected");
        Require(!IsValidModId("txex") && !IsValidModId("TX.EX") && !IsValidModId("ABCDEFGHIJKLM"),
                "invalid Mod ID accepted");
        Require(!MakePresetName("A.B") && !MakePresetName("   ") && !MakePresetName("Name", "wrong"),
                "invalid preset name accepted");
        Require(MakePresetName("Rain Coat", "TX9") == "TX9.Rain Coat", "reserved ID did not use the display name");
        ModRegistry registry;
        Require(registry.Register("TXEX", 5) && registry.Register("TXEX", 5) &&
                    !registry.Register("TXEX", 6) && registry.Owns("TXEX", 5) && !registry.Owns("TXEX", 6),
                "duplicate owner credential accepted");

        const OutfitPart item{0x0123456789abcdef, 0xf1e2d3c4, 0xa8b9, 6, 7, 0x0102030405060708};
        const OutfitSnapshot original{
            {{"A.B", "", "", 0, {}, {item}, 0x42080000},
             {"A_B", "", "", 0, {}, {}},
             {"A_B (2)", "", "", 0, {}, {}},
             {"Nude", "", "", 0, {}, {item}},
             {"TXEX.NUDE", "Nude", "TXEX", 5, {}, {item}}},
            true, "TXEX.NUDE", {item}, "TXEX-100-200-1", 277, 2510};
        const TestDirectory temp(argv[1]);
        const auto path = temp.path / "outfits.txex";
        const auto partial = temp.path / "partial.txex";

        Require(!PreparePresetMigration(original, temp.path / "missing" / "outfits.txex"),
                "migration allowed without a verified backup");
        auto migration = PreparePresetMigration(original, path);
        Require(migration.has_value(), "could not retry migration after a backup failure");
        Require(migration->outfits.size() == original.outfits.size() &&
                    migration->outfits.front().name == "A_B (3)" &&
                    migration->outfits[1].name == "A_B" && migration->outfits[2].name == "A_B (2)",
                "dotted name migration lost an outfit or changed an existing ordinary name");
        Require(migration->activePreset == "TXEX.Nude", "migration lost the active reserved outfit");
        const auto* alias = FindPreset(*migration, "TXEX.NUDE");
        Require(alias && alias->name == "TXEX.Nude" && alias->reservedBy == "TXEX" && alias->parts == std::vector{item},
                "migration lost the v1 alias, owner, or item identity");
        Require(FindPreset(*migration, "Nude") != alias, "same-label ordinary outfit was lost");
        const OutfitSnapshot aliasCollision{
            {{"A.OLD", "Coat", "A", 5, {}, {}}, {"A.Coat", "Jacket", "A", 5, {}, {}}}};
        auto aliasMigration = ConvertLegacyOutfits(aliasCollision);
        Require(aliasMigration && aliasMigration->outfits.front().name == "A.Coat (2)" &&
                    FindPreset(*aliasMigration, "A.Coat")->displayName == "Jacket",
                "a converted ID shadows another outfit's v1 alias");
        Require(ReadPresetBackup(path) == original, "backup failed round trip");
        auto otherSave = original;
        otherSave.catalogId = "TXEX-100-200-2";
        otherSave.outfits.pop_back();
        otherSave.activePreset = "Nude";
        const auto secondPath = temp.path / "other-save.txex";
        Require(PreparePresetMigration(otherSave, secondPath).has_value() &&
                    ReadPresetBackup(secondPath) == otherSave && ReadPresetBackup(path) == original,
                "a second save's migration lost its catalog or replaced the first save's backup");

        const auto legacyPath = temp.path / "legacy.txex";
        {
            std::ifstream versionTwo(path, std::ios::binary);
            const std::string contents{std::istreambuf_iterator<char>(versionTwo), {}};
            constexpr std::string_view legacyHeader = "TXEXPRE\1";
            const auto payload = legacyHeader.size() + sizeof(std::uint32_t) * 3 + original.catalogId.size();
            std::ofstream legacy(legacyPath, std::ios::binary);
            legacy << legacyHeader << std::string_view(contents).substr(payload);
        }
        auto legacySnapshot = original;
        legacySnapshot.catalogId.clear();
        legacySnapshot.saveVersion = 0;
        legacySnapshot.gameVersion = 0;
        Require(ReadPresetBackup(legacyPath) == legacySnapshot, "backup reader did not accept the earlier format");
        Require(PreparePresetMigration(original, path) == migration,
                "could not reuse a verified backup after an interrupted migration");
        auto changedSinceBackup = original;
        changedSinceBackup.active = false;
        Require(!PreparePresetMigration(changedSinceBackup, path),
                "migration reused a backup made for a different catalog");
        Require(!WriteVerifiedPresetBackup(path, *migration) && ReadPresetBackup(path) == original,
                "an existing original backup was overwritten");

        std::filesystem::copy_file(path, partial);
        std::filesystem::resize_file(partial, std::filesystem::file_size(partial) - 1);
        Require(!ReadPresetBackup(partial), "truncated backup accepted");
        Require(original.outfits.front().name == "A.B", "preparing a migration mutated the original catalog");
        const auto stock = ConvertForUninstall(*migration);
        Require(!stock.active && stock.activeParts.empty() && stock.outfits.size() == 4 &&
                    !FindPreset(stock, "TXEX.NUDE") && FindPreset(stock, "Nude"),
                "uninstall conversion lost a user outfit or kept a reserved outfit");
        auto ordinaryActive = *migration;
        ordinaryActive.activePreset = "Nude";
        const auto stockActive = ConvertForUninstall(ordinaryActive);
        Require(stockActive.active && stockActive.activeParts == ordinaryActive.activeParts &&
                    stockActive.activePreset == "Nude",
                "uninstall conversion changed the active ordinary outfit");
        auto renamedActive = ordinaryActive;
        renamedActive.outfits[3].displayName = "Everyday";
        Require(ConvertForUninstall(renamedActive).activePreset == "Everyday",
                "uninstall did not remap the active outfit to its exported name");
        Require(!PreparePresetUninstall(*migration, temp.path / "missing" / "uninstall.txex"),
                "uninstall was prepared without a backup");
        const auto uninstallPath = temp.path / "uninstall.txex";
        auto duplicate = *migration;
        duplicate.outfits[1].displayName = duplicate.outfits[0].displayName;
        Require(!PreparePresetUninstall(duplicate, uninstallPath) && !std::filesystem::exists(uninstallPath),
                "uninstall accepted ambiguous exported names");
        Require(PreparePresetUninstall(*migration, uninstallPath) == stock &&
                    ReadPresetBackup(uninstallPath) == migration,
                "uninstall did not preserve a verified copy of the original catalog");
        Require(PreparePresetUninstall(*migration, uninstallPath) == stock &&
                    !PreparePresetUninstall(ordinaryActive, uninstallPath),
                "uninstall retry accepted a backup from another catalog");
    }
    catch (const std::exception& failure)
    {
        std::cerr << failure.what() << '\n';
        return 1;
    }
}
