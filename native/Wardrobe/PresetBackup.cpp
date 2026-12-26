#include "PresetCatalog.hpp"

#include <Windows.h>
#include <bcrypt.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <concepts>
#include <fstream>
#include <sstream>

namespace TransmogEX::Wardrobe
{
	namespace
	{
		constexpr std::string_view legacyFormat = "TXEXPRE\1";
		constexpr std::string_view catalogFormat = "TXEXPRE\2";
		constexpr std::string_view format = "TXEXPRE\3";
		constexpr std::size_t maxEntries = 100'000;
		constexpr std::size_t maxText = 4'096;
		constexpr std::size_t maxFileBytes = 16 * 1024 * 1024;

		class Sha256
		{
		public:
			Sha256()
			{
				if (BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, 0) >= 0)
					BCryptCreateHash(algorithm, &hash, nullptr, 0, nullptr, 0, 0);
			}
			~Sha256()
			{
				if (hash) BCryptDestroyHash(hash);
				if (algorithm) BCryptCloseAlgorithmProvider(algorithm, 0);
			}
			Sha256(const Sha256&) = delete;
			Sha256& operator=(const Sha256&) = delete;

			bool Add(std::string_view bytes) const
			{
				return hash && BCryptHashData(hash, reinterpret_cast<PUCHAR>(const_cast<char*>(bytes.data())),
					static_cast<ULONG>(bytes.size()), 0) >= 0;
			}

			std::optional<std::string> Finish() const
			{
				std::array<unsigned char, 32> digest{};
				if (!hash || BCryptFinishHash(hash, digest.data(), static_cast<ULONG>(digest.size()), 0) < 0)
					return std::nullopt;
				std::string result;
				for (const auto byte : digest)
				{
					result.push_back("0123456789abcdef"[byte >> 4]);
					result.push_back("0123456789abcdef"[byte & 15]);
				}
				return result;
			}

		private:
			BCRYPT_ALG_HANDLE algorithm{};
			BCRYPT_HASH_HANDLE hash{};
		};

		std::optional<std::string> Digest(std::string_view bytes)
		{
			Sha256 digest;
			return digest.Add(bytes) ? digest.Finish() : std::nullopt;
		}

		class Writer
		{
		public:
			template <std::unsigned_integral T>
			void Number(T value)
			{
				for (std::size_t byte = 0; byte < sizeof(T); ++byte)
					stream.put(static_cast<char>((std::uint64_t(value) >> (byte * 8)) & 0xff));
			}

			bool Count(std::size_t count, std::size_t max)
			{
				if (count > max)
					return false;
				Number(static_cast<std::uint32_t>(count));
				return true;
			}

			bool Text(std::string_view text)
			{
				if (!Count(text.size(), maxText))
					return false;
				stream.write(text.data(), static_cast<std::streamsize>(text.size()));
				return bool(stream);
			}

			bool Parts(const std::vector<OutfitPart>& parts)
			{
				if (!Count(parts.size(), maxEntries))
					return false;
				for (const auto& part : parts)
				{
					Number(part.itemRecord);
					Number(part.itemSeed);
					Number(part.itemCounter);
					Number(part.itemStructure);
					Number(part.itemFlags);
					Number(part.slot);
				}
				return bool(stream);
			}

			std::ostringstream stream;
		};

		class Reader
		{
		public:
			explicit Reader(std::string_view bytes) : stream(std::string(bytes), std::ios::binary) {}

			template <std::unsigned_integral T>
			T Number()
			{
				std::uint64_t value = 0;
				for (std::size_t byte = 0; byte < sizeof(T); ++byte)
				{
					const int next = stream.get();
					if (next == std::char_traits<char>::eof())
						return 0;
					value |= std::uint64_t(next) << (byte * 8);
				}
				return static_cast<T>(value);
			}

			std::uint32_t Count(std::size_t max)
			{
				auto count = Number<std::uint32_t>();
				if (count > max)
				{
					stream.setstate(std::ios::failbit);
					return 0;
				}
				return count;
			}

			std::string Text()
			{
				std::string text(Count(maxText), '\0');
				stream.read(text.data(), static_cast<std::streamsize>(text.size()));
				return text;
			}

			std::vector<OutfitPart> Parts()
			{
				std::vector<OutfitPart> parts(Count(maxEntries));
				for (auto& part : parts)
				{
					part = { Number<std::uint64_t>(), Number<std::uint32_t>(), Number<std::uint16_t>(),
							Number<std::uint8_t>(), Number<std::uint8_t>(), Number<std::uint64_t>() };
					if (!stream)
						break;
				}
				return parts;
			}

			std::istringstream stream;
		};

		std::optional<std::string> Encode(const OutfitSnapshot& snapshot)
		{
			Writer writer;
			writer.stream << format;
			if (!writer.Text(snapshot.catalogId))
				return std::nullopt;
			writer.Number(snapshot.saveVersion);
			writer.Number(snapshot.gameVersion);
			if (!writer.Text(snapshot.sourceBackupKey))
				return std::nullopt;
			writer.Number<std::uint8_t>(snapshot.active);
			if (!writer.Text(snapshot.activePreset) || !writer.Parts(snapshot.activeParts) ||
				!writer.Count(snapshot.outfits.size(), maxEntries))
				return std::nullopt;

			for (const auto& outfit : snapshot.outfits)
			{
				if (!writer.Text(outfit.name) || !writer.Text(outfit.displayName) || !writer.Text(outfit.reservedBy))
					return std::nullopt;
				writer.Number(outfit.credentialHash);
				writer.Number(outfit.timestampBits);
				if (!writer.Count(outfit.aliases.size(), maxEntries))
					return std::nullopt;
				for (const auto& alias : outfit.aliases)
				{
					if (!writer.Text(alias))
						return std::nullopt;
				}
				if (!writer.Parts(outfit.parts) || writer.stream.view().size() > maxFileBytes)
					return std::nullopt;
			}
			auto payload = std::move(writer.stream).str();
			const auto digest = Digest(payload);
			if (!digest || payload.size() + digest->size() > maxFileBytes)
				return std::nullopt;
			payload += *digest;
			return payload;
		}
	}

	static std::optional<OutfitSnapshot> ReadBackup(const std::filesystem::path& path, bool reportAccessErrors)
	{
		std::error_code error;
		const auto size = std::filesystem::file_size(path, error);
		if (error)
		{
			if (reportAccessErrors && error != std::errc::no_such_file_or_directory &&
				error != std::errc::not_a_directory && error != std::errc::is_a_directory)
				throw std::filesystem::filesystem_error("Could not inspect preset backup", path, error);
			return std::nullopt;
		}
		if (size < format.size() || size > maxFileBytes)
			return std::nullopt;
		std::ifstream file(path, std::ios::binary);
		if (!file && reportAccessErrors)
			throw std::filesystem::filesystem_error("Could not open preset backup", path, std::make_error_code(std::errc::io_error));
		std::string payload(static_cast<std::size_t>(size), '\0');
		if (!file.read(payload.data(), static_cast<std::streamsize>(payload.size())) ||
			file.peek() != std::char_traits<char>::eof())
		{
			if (file.bad() && reportAccessErrors)
				throw std::filesystem::filesystem_error("Could not read preset backup", path, std::make_error_code(std::errc::io_error));
			return std::nullopt;
		}
		if (payload.starts_with(format))
		{
			if (payload.size() < format.size() + 64)
				return std::nullopt;
			const auto body = std::string_view(payload).substr(0, payload.size() - 64);
			if (Digest(body) != payload.substr(body.size()))
				return std::nullopt;
			payload.resize(body.size());
		}
		Reader reader(payload);
		std::string header(format.size(), '\0');
		reader.stream.read(header.data(), static_cast<std::streamsize>(header.size()));
		if (header != format && header != catalogFormat && header != legacyFormat)
			return std::nullopt;
		OutfitSnapshot snapshot;
		if (header != legacyFormat)
		{
			snapshot.catalogId = reader.Text();
			snapshot.saveVersion = reader.Number<std::uint32_t>();
			snapshot.gameVersion = reader.Number<std::uint32_t>();
			if (header == format)
				snapshot.sourceBackupKey = reader.Text();
		}
		const auto active = reader.Number<std::uint8_t>();
		if (active > 1)
			return std::nullopt;
		snapshot.active = active == 1;
		snapshot.activePreset = reader.Text();
		snapshot.activeParts = reader.Parts();
		snapshot.outfits.resize(reader.Count(maxEntries));
		for (auto& outfit : snapshot.outfits)
		{
			outfit.name = reader.Text();
			outfit.displayName = reader.Text();
			outfit.reservedBy = reader.Text();
			outfit.credentialHash = reader.Number<std::uint64_t>();
			outfit.timestampBits = reader.Number<std::uint32_t>();
			outfit.aliases.resize(reader.Count(maxEntries));
			for (auto& alias : outfit.aliases)
				alias = reader.Text();
			outfit.parts = reader.Parts();
			if (!reader.stream)
				return std::nullopt;
		}
		if (!reader.stream || reader.stream.peek() != std::char_traits<char>::eof())
			return std::nullopt;
		return snapshot;
	}

	std::optional<OutfitSnapshot> ReadPresetBackup(const std::filesystem::path& path)
	{
		return ReadBackup(path, false);
	}

	static bool WriteBackup(const std::filesystem::path& path, const OutfitSnapshot& snapshot, bool replace)
	{
		const auto contents = Encode(snapshot);
		if (!contents)
			return false;
		static std::atomic_uint64_t sequence{};
		auto pending = path;
		pending += L"." + std::to_wstring(GetCurrentProcessId()) + L"." +
			std::to_wstring(std::chrono::steady_clock::now().time_since_epoch().count()) + L"." +
			std::to_wstring(++sequence) + L".tmp";
		const auto file = CreateFileW(pending.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
		if (file == INVALID_HANDLE_VALUE)
			return false;
		DWORD written = 0;
		const auto size = static_cast<DWORD>(contents->size());
		const bool flushed = WriteFile(file, contents->data(), size, &written, nullptr) && written == size &&
			FlushFileBuffers(file);
		const bool closed = CloseHandle(file);
		const DWORD flags = MOVEFILE_WRITE_THROUGH | (replace ? MOVEFILE_REPLACE_EXISTING : 0);
		if (flushed && closed && ReadPresetBackup(pending) == snapshot &&
			MoveFileExW(pending.c_str(), path.c_str(), flags))
			return true;
		DeleteFileW(pending.c_str());
		return false;
	}

	bool WriteVerifiedPresetBackup(const std::filesystem::path& path, const OutfitSnapshot& snapshot)
	{
		return WriteBackup(path, snapshot, false);
	}

	std::optional<std::string> FingerprintSave(const std::filesystem::path& path)
	{
		const auto file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
			FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
		if (file == INVALID_HANDLE_VALUE)
			return std::nullopt;
		Sha256 digest;
		std::array<char, 64 * 1024> buffer{};
		DWORD count{};
		bool good = true;
		bool hasData = false;
		while ((good = ReadFile(file, buffer.data(), static_cast<DWORD>(buffer.size()), &count, nullptr) != 0) && count)
		{
			hasData = true;
			if (!(good = digest.Add({buffer.data(), count})))
				break;
		}
		CloseHandle(file);
		return good && hasData ? digest.Finish() : std::nullopt;
	}

	bool IsSaveFingerprint(std::string_view value) noexcept
	{
		return value.size() == 64 && std::ranges::all_of(value, [](char c) {
			return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f');
		});
	}

	static std::filesystem::path OriginalBackupPath(const std::filesystem::path& cache, std::string_view fingerprint)
	{
		return cache / "originals" / (std::string(fingerprint) + ".txex");
	}

	static bool ValidOriginal(const OutfitSnapshot& original)
	{
		const auto validId = [](std::uint64_t id) {
			// TweakDBID stores the hash in the first four bytes and the name length in the fifth.
			return (id & 0xFFFFFFFF) && ((id >> 32) & 0xFF);
		};
		const auto validPart = [&](const OutfitPart& part) {
			return part.itemSeed && validId(part.itemRecord) && validId(part.slot);
		};
		const auto& id = original.catalogId;
		return id.starts_with("TXEX-") && id.size() > 5 && id.size() <= 80 &&
			std::ranges::all_of(std::string_view(id).substr(5), [](char c) { return (c >= '0' && c <= '9') || c == '-'; }) &&
			!original.outfits.empty() && std::ranges::all_of(original.activeParts, validPart) &&
			std::ranges::all_of(original.outfits, [&](const auto& outfit) {
				return std::ranges::all_of(outfit.parts, validPart);
			});
	}

	std::optional<OutfitSnapshot> ReadOriginalBackup(const std::filesystem::path& cache, std::string_view fingerprint)
	{
		if (!IsSaveFingerprint(fingerprint))
			return std::nullopt;
		const auto snapshot = ReadBackup(OriginalBackupPath(cache, fingerprint), true);
		if (!snapshot || snapshot->sourceBackupKey != fingerprint || !ValidOriginal(*snapshot))
			return std::nullopt;
		return ConvertLegacyOutfits(*snapshot);
	}

	RecoveryBackup FindRecoveryBackup(const std::filesystem::path& cache, std::string_view exact, std::string_view linked)
	{
		if (!IsSaveFingerprint(exact))
			return {};
		if (auto original = ReadOriginalBackup(cache, exact))
			return { std::move(original), true, false };
		if (IsSaveFingerprint(linked) && linked != exact)
			return { ReadOriginalBackup(cache, linked), false, true };
		return {};
	}

	std::optional<OutfitSnapshot> UpsertOriginalBackup(const std::filesystem::path& cache,
		std::string_view fingerprint, const OutfitSnapshot& original)
	{
		if (!IsSaveFingerprint(fingerprint) || !ValidOriginal(original))
			return std::nullopt;
		auto snapshot = original;
		snapshot.sourceBackupKey = fingerprint;
		const auto path = OriginalBackupPath(cache, fingerprint);
		std::error_code error;
		std::filesystem::create_directories(path.parent_path(), error);
		if (error)
			return std::nullopt;
		const auto previous = ReadBackup(path, true);
		if (previous && previous->sourceBackupKey == fingerprint && ValidOriginal(*previous))
			snapshot.catalogId = previous->catalogId;
		auto converted = ConvertLegacyOutfits(snapshot);
		if (!converted || (previous != snapshot && !WriteBackup(path, snapshot, true)))
			return std::nullopt;
		return converted;
	}
}
