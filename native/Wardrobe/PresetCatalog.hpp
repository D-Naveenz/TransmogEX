#pragma once

#include <cstdint>
#include <filesystem>
#include <functional>
#include <map>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace TransmogEX::Wardrobe
{
	struct OutfitPart
	{
		std::uint64_t itemRecord{};
		std::uint32_t itemSeed{};
		std::uint16_t itemCounter{};
		std::uint8_t itemStructure{};
		std::uint8_t itemFlags{};
		std::uint64_t slot{};

		bool operator==(const OutfitPart&) const = default;
	};

	struct OutfitPreset
	{
		std::string name;
		std::string displayName;
		std::string reservedBy;
		std::uint64_t credentialHash{};
		std::vector<std::string> aliases;
		std::vector<OutfitPart> parts;
		std::uint32_t timestampBits{};

		bool operator==(const OutfitPreset&) const = default;
	};

	struct OutfitSnapshot
	{
		std::vector<OutfitPreset> outfits;
		bool active{};
		std::string activePreset;
		std::vector<OutfitPart> activeParts;
		std::string catalogId;
		std::uint32_t saveVersion{};
		std::uint32_t gameVersion{};
		std::string sourceBackupKey;

		bool operator==(const OutfitSnapshot&) const = default;
	};

	bool IsValidModId(std::string_view id) noexcept;
	bool IsValidDisplayName(std::string_view name) noexcept;
	std::optional<std::string> MakePresetName(std::string_view displayName, std::string_view owner = {});
	const OutfitPreset* FindPreset(const OutfitSnapshot& catalog, std::string_view name);

	class ModRegistry
	{
	public:
		bool Register(std::string_view id, std::uint64_t credentialHash);
		bool Owns(std::string_view id, std::uint64_t credentialHash) const;

	private:
		std::map<std::string, std::uint64_t, std::less<>> owners_;
	};

	std::optional<OutfitSnapshot> ConvertLegacyOutfits(const OutfitSnapshot& original);
	OutfitSnapshot ConvertForUninstall(const OutfitSnapshot& catalog);
	std::optional<OutfitSnapshot> PreparePresetUninstall(
		const OutfitSnapshot& original, const std::filesystem::path& backupPath);
	std::optional<OutfitSnapshot> PreparePresetMigration(
		const OutfitSnapshot& original, const std::filesystem::path& backupPath);

	std::optional<OutfitSnapshot> ReadPresetBackup(const std::filesystem::path& path);
	bool WriteVerifiedPresetBackup(const std::filesystem::path& path, const OutfitSnapshot& snapshot);
	std::optional<std::string> FingerprintSave(const std::filesystem::path& path);
	bool IsSaveFingerprint(std::string_view value) noexcept;
	std::optional<OutfitSnapshot> UpsertOriginalBackup(const std::filesystem::path& cache,
		std::string_view fingerprint, const OutfitSnapshot& original);
	std::optional<OutfitSnapshot> ReadOriginalBackup(const std::filesystem::path& cache,
		std::string_view fingerprint);

	enum class CatalogPresence { Absent, Valid, Invalid };
	enum class PresetLoadAction { Defer, Migrate, Attach, Hydrate, Recover };
	PresetLoadAction ClassifyPresetLoad(CatalogPresence stock, CatalogPresence saved, bool mirrorsMatch) noexcept;

	struct RecoveryBackup
	{
		std::optional<OutfitSnapshot> catalog;
		bool exact{};
		bool triedLinked{};
	};
	RecoveryBackup FindRecoveryBackup(const std::filesystem::path& cache,
		std::string_view exact, std::string_view linked);
	std::optional<OutfitSnapshot> MakeFactoryPresetCatalog(std::string_view catalogId, std::uint64_t credentialHash);

	struct RecoveryFailure
	{
		std::uint32_t transaction;
		std::string_view fingerprint;
		std::int32_t schema, stockCount, savedCount;
		std::string_view source, exactLookup, linkedLookup, step;
	};
	void ReportRecoveryFailure(const RecoveryFailure& failure,
		const std::function<void(std::string_view)>& report, const std::function<void()>& terminate);
}
