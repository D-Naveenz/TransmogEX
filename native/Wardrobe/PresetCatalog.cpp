#include "PresetCatalog.hpp"

#include <algorithm>
#include <set>

namespace TransmogEX::Wardrobe
{
bool IsValidModId(std::string_view id) noexcept
{
    return !id.empty() && id.size() <= 12 && std::ranges::all_of(id, [](char c) {
        return (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
    });
}

bool IsValidDisplayName(std::string_view name) noexcept
{
    return name.find_first_not_of(' ') != std::string_view::npos &&
           std::ranges::none_of(name, [](unsigned char c) { return c == '.' || c < 32 || c == 127; });
}

std::optional<std::string> MakePresetName(std::string_view displayName, std::string_view owner)
{
    if (!IsValidDisplayName(displayName) || (!owner.empty() && !IsValidModId(owner)))
        return std::nullopt;
    if (owner.empty())
        return std::string(displayName);
    return std::string(owner) + "." + std::string(displayName);
}

const OutfitPreset* FindPreset(const OutfitSnapshot& catalog, std::string_view name)
{
    for (const auto& outfit : catalog.outfits)
    {
        if (outfit.name == name)
            return &outfit;
    }
    for (const auto& outfit : catalog.outfits)
    {
        if (std::ranges::find(outfit.aliases, name) != outfit.aliases.end())
            return &outfit;
    }
    return nullptr;
}

bool ModRegistry::Register(std::string_view id, std::uint64_t credentialHash)
{
    if (!IsValidModId(id) || credentialHash == 0)
        return false;
    return owners_.try_emplace(std::string(id), credentialHash).first->second == credentialHash;
}

bool ModRegistry::Owns(std::string_view id, std::uint64_t credentialHash) const
{
    const auto owner = owners_.find(id);
    return owner != owners_.end() && owner->second == credentialHash;
}

std::optional<OutfitSnapshot> ConvertLegacyOutfits(const OutfitSnapshot& original)
{
    std::set<std::string, std::less<>> oldNames;
    std::set<std::string, std::less<>> claimed;
    for (const auto& entry : original.outfits)
    {
        if (entry.name.empty() || !oldNames.insert(entry.name).second)
            return std::nullopt;
        if (entry.reservedBy.empty() && IsValidDisplayName(entry.name))
            claimed.insert(entry.name);
    }

    auto converted = original;
    for (auto& outfit : converted.outfits)
    {
        const auto originalName = outfit.name;
        const bool reserved = !outfit.reservedBy.empty();
        if (!reserved)
            outfit.displayName = originalName;
        else if (outfit.credentialHash == 0)
            return std::nullopt;

        const auto originalDisplayName = outfit.displayName;
        std::ranges::replace(outfit.displayName, '.', '_');
        const auto name = MakePresetName(outfit.displayName, outfit.reservedBy);
        if (!name)
            return std::nullopt;
        outfit.name = *name;
        if (reserved || originalDisplayName != outfit.displayName)
        {
            const auto base = outfit.displayName;
            for (std::size_t suffix = 2;
                 (outfit.name != originalName && oldNames.contains(outfit.name)) || !claimed.insert(outfit.name).second;
                 ++suffix)
            {
                outfit.displayName = base + " (" + std::to_string(suffix) + ")";
                outfit.name = *MakePresetName(outfit.displayName, outfit.reservedBy);
            }
        }
        if (originalName != outfit.name)
        {
            if (original.activePreset == originalName)
                converted.activePreset = outfit.name;
            if (reserved && std::ranges::find(outfit.aliases, originalName) == outfit.aliases.end())
                outfit.aliases.push_back(originalName);
        }
    }
    return converted;
}

OutfitSnapshot ConvertForUninstall(const OutfitSnapshot& catalog)
{
    auto result = catalog;
    const auto* active = FindPreset(catalog, result.activePreset);
    if (active && !active->reservedBy.empty())
    {
        result.active = false;
        result.activePreset.clear();
        result.activeParts.clear();
    }
    else if (active)
    {
        result.activePreset = active->displayName;
    }
    std::erase_if(result.outfits, [](const auto& outfit) { return !outfit.reservedBy.empty(); });
    for (auto& outfit : result.outfits)
    {
        outfit.name = outfit.displayName;
        outfit.aliases.clear();
        outfit.credentialHash = 0;
    }
    return result;
}

std::optional<OutfitSnapshot> PreparePresetUninstall(
    const OutfitSnapshot& original, const std::filesystem::path& backupPath)
{
    auto converted = ConvertForUninstall(original);
    std::set<std::string, std::less<>> names;
    for (const auto& outfit : converted.outfits)
    {
        if (!IsValidDisplayName(outfit.name) || !names.insert(outfit.name).second)
            return std::nullopt;
    }
    if (!WriteVerifiedPresetBackup(backupPath, original) && ReadPresetBackup(backupPath) != original)
        return std::nullopt;
    return converted;
}

std::optional<OutfitSnapshot> PreparePresetMigration(
    const OutfitSnapshot& original, const std::filesystem::path& backupPath)
{
    auto converted = ConvertLegacyOutfits(original);
    if (!converted)
        return std::nullopt;
    if (!WriteVerifiedPresetBackup(backupPath, original) && ReadPresetBackup(backupPath) != original)
        return std::nullopt;
    return converted;
}
}
