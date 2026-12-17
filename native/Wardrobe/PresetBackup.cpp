#include "PresetCatalog.hpp"

#include <Windows.h>
#include <concepts>
#include <fstream>
#include <sstream>

namespace TransmogEX::Wardrobe
{
namespace
{
constexpr std::string_view legacyFormat = "TXEXPRE\1";
constexpr std::string_view format = "TXEXPRE\2";
constexpr std::size_t maxEntries = 100'000;
constexpr std::size_t maxText = 4'096;
constexpr std::size_t maxFileBytes = 16 * 1024 * 1024;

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
    explicit Reader(const std::filesystem::path& path) : stream(path, std::ios::binary) {}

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
            part = {Number<std::uint64_t>(), Number<std::uint32_t>(), Number<std::uint16_t>(),
                    Number<std::uint8_t>(), Number<std::uint8_t>(), Number<std::uint64_t>()};
            if (!stream)
                break;
        }
        return parts;
    }

    std::ifstream stream;
};

std::optional<std::string> Encode(const OutfitSnapshot& snapshot)
{
    Writer writer;
    writer.stream << format;
    if (!writer.Text(snapshot.catalogId))
        return std::nullopt;
    writer.Number(snapshot.saveVersion);
    writer.Number(snapshot.gameVersion);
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
    return std::move(writer.stream).str();
}
}

std::optional<OutfitSnapshot> ReadPresetBackup(const std::filesystem::path& path)
{
    std::error_code error;
    if (std::filesystem::file_size(path, error) > maxFileBytes || error)
        return std::nullopt;
    Reader reader(path);
    std::string header(format.size(), '\0');
    reader.stream.read(header.data(), static_cast<std::streamsize>(header.size()));
    if (header != format && header != legacyFormat)
        return std::nullopt;
    OutfitSnapshot snapshot;
    if (header == format)
    {
        snapshot.catalogId = reader.Text();
        snapshot.saveVersion = reader.Number<std::uint32_t>();
        snapshot.gameVersion = reader.Number<std::uint32_t>();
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

bool WriteVerifiedPresetBackup(const std::filesystem::path& path, const OutfitSnapshot& snapshot)
{
    const auto contents = Encode(snapshot);
    if (!contents)
        return false;
    auto pending = path;
    pending += L".tmp";
    const auto file = CreateFileW(pending.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE)
        return false;
    DWORD written = 0;
    const auto size = static_cast<DWORD>(contents->size());
    const bool flushed = WriteFile(file, contents->data(), size, &written, nullptr) && written == size &&
                         FlushFileBuffers(file);
    const bool closed = CloseHandle(file);
    if (flushed && closed && ReadPresetBackup(pending) == snapshot && MoveFileW(pending.c_str(), path.c_str()))
        return true;
    DeleteFileW(pending.c_str());
    return false;
}
}
