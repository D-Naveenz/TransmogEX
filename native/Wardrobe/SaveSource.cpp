#include "SaveSource.hpp"

#if TRANSMOGEX_SAVE_STREAM_PROBE
#include "PresetCatalog.hpp"
#include "SaveSourceState.hpp"
#include "Utilities/Log.hpp"

#include <RED4ext/Api/v1/Sdk.hpp>
#include <RED4ext/CString.hpp>
#include <RED4ext/Scripting/Natives/gameIGameSystem.hpp>
#include <cstddef>
#include <array>
#include <expected>
#include <format>
#include <memory>
#include <mutex>
#include <ShlObj.h>

#if defined(TRANSMOGEX_RUST_FRAMEWORK)
extern "C" std::uint64_t txex_begin_save_source();
extern "C" bool txex_complete_save_source(std::uint64_t attempt, bool succeeded, const char *hash, std::size_t length);
extern "C" bool txex_take_save_source(bool ready, bool restored, std::uint64_t *attempt, char *hash);
#endif
#endif

namespace TransmogEX::Wardrobe
{
namespace
{
#if TRANSMOGEX_SAVE_STREAM_PROBE
using Utilities::Log;
using Utilities::LogLevel;
std::mutex sourceMutex;
#if defined(TRANSMOGEX_RUST_FRAMEWORK)
// Rust owns the attempt state for the Cargo build. The SDK adapter keeps the
// engine string, file lookup, and detour ABI on this side of the boundary.
class SourceAdapter
{
  public:
	std::uint64_t Begin() { return txex_begin_save_source(); }

	bool Complete(std::uint64_t attempt, bool success, const std::optional<std::string> &fingerprint)
	{
		return txex_complete_save_source(attempt, success, fingerprint ? fingerprint->data() : nullptr,
		                                 fingerprint ? fingerprint->size() : 0);
	}

	SaveSourceObservation End() { return Take(false, false); }
	SaveSourceObservation Ready(bool restored) { return Take(true, restored); }

  private:
	static SaveSourceObservation Take(bool ready, bool restored)
	{
		SaveSourceObservation observed;
		std::array<char, 64> hash{};
		if (txex_take_save_source(ready, restored, &observed.attempt, hash.data()))
			observed.fingerprint.emplace(hash.data(), hash.size());
		return observed;
	}
};
SourceAdapter source;
#else
SaveSourceState source;
#endif

// RVAs and virtual slots verified against the installed Windows 2.51 executable.
constexpr auto containerVtableRva = 0x47B22B0;
constexpr auto onGameLoadRva = 0x21228A0u;
constexpr auto onGameLoadSlot = 0x148 / sizeof(void *);
constexpr auto loadStreamVtableRva = 0x49F1F30;
constexpr auto getSaveNameRva = 0x39BD550;
constexpr auto getSaveNameSlot = 0x58 / sizeof(void *);
std::uintptr_t imageBase{};
using Load = void (*)(RED4ext::game::IGameSystem *, const RED4ext::JobGroup &, bool &, void *);
using GetSaveName = RED4ext::CString *(*)(const void *, void *);
Load originalLoad{};

std::expected<std::string, const char *> ReadSource(const void *stream, std::uint64_t attempt)
{
	if (!stream)
		return std::unexpected("null_stream");
	const auto vtable = *static_cast<void *const *const *>(stream);
	if (reinterpret_cast<std::uintptr_t>(vtable) != imageBase + loadStreamVtableRva ||
	    reinterpret_cast<std::uintptr_t>(vtable[getSaveNameSlot]) != imageBase + getSaveNameRva)
		return std::unexpected("unverified_stream");

	// MSVC returns the CString by value: RCX is the stream, RDX is uninitialized result storage.
	alignas(RED4ext::CString) std::byte storage[sizeof(RED4ext::CString)];
	const auto name = reinterpret_cast<GetSaveName>(vtable[getSaveNameSlot])(stream, storage);
	if (static_cast<void *>(name) != storage)
		return std::unexpected("unexpected_string_result");
	const std::unique_ptr<RED4ext::CString, decltype(&std::destroy_at<RED4ext::CString>)>
	    result(name, std::destroy_at<RED4ext::CString>);
	const std::string_view rawName(result->c_str(), result->Length());
	const auto slot = ParseSaveSlot(rawName);
	if (!slot)
	{
		const auto preview = std::format("{:?}", rawName.substr(0, 120));
		Log::Write(LogLevel::Warning, "preset_source phase=stream_name attempt=%llu name=%s",
		           attempt, preview.c_str());
		return std::unexpected("unrecognized_slot");
	}

	PWSTR directory{};
	const auto folderResult = SHGetKnownFolderPath(FOLDERID_SavedGames, 0, nullptr, &directory);
	const std::unique_ptr<wchar_t, decltype(&CoTaskMemFree)> root(directory, CoTaskMemFree);
	if (FAILED(folderResult) || !root)
		return std::unexpected("saved_games_unavailable");
	std::error_code error;
	const auto base = std::filesystem::canonical(std::filesystem::path(root.get()) /
	                                                 "CD Projekt Red" / "Cyberpunk 2077",
	                                             error);
	if (error)
		return std::unexpected("save_root_unavailable");
	const auto path = base / *slot / "sav.dat";
	const auto selected = std::filesystem::canonical(path, error);
	if (error || selected != path)
		return std::unexpected("save_path_unavailable");
	auto fingerprint = FingerprintSave(selected);
	if (!fingerprint)
		return std::unexpected("fingerprint_unavailable");
	Log::Write(LogLevel::Info, "preset_source phase=stream attempt=%llu slot=%.*s fingerprint=%s",
	           attempt, static_cast<int>(slot->size()), slot->data(), fingerprint->c_str());
	return std::move(*fingerprint);
}

void OnLoad(RED4ext::game::IGameSystem *system, const RED4ext::JobGroup &jobs, bool &success, void *stream)
{
	std::uint64_t attempt;
	{
		const std::scoped_lock lock(sourceMutex);
		attempt = source.Begin();
		Log::Write(LogLevel::Info, "preset_source phase=load_begin attempt=%llu", attempt);
	}
	std::optional<std::string> fingerprint;
	try
	{
		auto observed = ReadSource(stream, attempt);
		if (observed)
			fingerprint = std::move(*observed);
		else
			Log::Write(LogLevel::Warning, "preset_source phase=stream attempt=%llu result=%s",
			           attempt, observed.error());
	}
	catch (const std::exception &)
	{
		Log::Write(LogLevel::Warning, "preset_source phase=stream attempt=%llu result=read_exception", attempt);
	}
	originalLoad(system, jobs, success, stream);
	const std::scoped_lock lock(sourceMutex);
	const auto observed = fingerprint.has_value();
	const auto current = source.Complete(attempt, success, std::move(fingerprint));
	Log::Write(LogLevel::Info, "preset_source phase=load_return attempt=%llu local_success=%d pending=%d current=%d",
	           attempt, success, success && observed && current, current);
}

#endif
} // namespace

void RegisterSaveSource(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk &sdk)
{
#if TRANSMOGEX_SAVE_STREAM_PROBE
	Log::Write(LogLevel::Info, "preset_source phase=probe recovery=%d", TRANSMOGEX_ENABLE_SAVE_RECOVERY);
	const auto image = GetModuleHandleW(nullptr);
	imageBase = reinterpret_cast<std::uintptr_t>(image);
	// Attach during plugin loading so the first restore can be observed before a game system is available for lookup.
	const auto vtable = reinterpret_cast<void *const *>(imageBase + containerVtableRva);
	const auto entry = vtable + onGameLoadSlot;
	MEMORY_BASIC_INFORMATION page{};
	if (!image || !VirtualQuery(entry, &page, sizeof(page)) || page.AllocationBase != image ||
	    page.State != MEM_COMMIT || (page.Protect & (PAGE_NOACCESS | PAGE_GUARD)) ||
	    reinterpret_cast<std::uintptr_t>(*entry) != imageBase + onGameLoadRva)
	{
		Log::Write(LogLevel::Error, "preset_source phase=hook installed=0 reason=unverified_container");
		return;
	}
	const auto installed = sdk.hooking->Attach(handle, *entry, reinterpret_cast<void *>(&OnLoad),
	                                           reinterpret_cast<void **>(&originalLoad));
	Log::Write(installed ? LogLevel::Info : LogLevel::Error,
	           "preset_source phase=hook installed=%d target_rva=0x%X", installed, onGameLoadRva);
#else
	(void)handle;
	(void)sdk;
#endif
}

void ResetSaveSource()
{
#if TRANSMOGEX_SAVE_STREAM_PROBE
	const std::scoped_lock lock(sourceMutex);
	const auto ended = source.End();
	Log::Write(LogLevel::Info, "preset_source phase=session_ending cleared_attempt=%llu", ended.attempt);
#endif
}

std::optional<std::string> ConsumeSaveFingerprint(bool restored)
{
#if TRANSMOGEX_SAVE_STREAM_PROBE
	const std::scoped_lock lock(sourceMutex);
	auto observed = source.Ready(restored);
	Log::Write(LogLevel::Info, "preset_source phase=session_ready restored=%d attempt=%llu fingerprint=%s",
	           restored, observed.attempt, observed.fingerprint ? observed.fingerprint->c_str() : "none");
#if TRANSMOGEX_ENABLE_SAVE_RECOVERY
	return std::move(observed.fingerprint);
#endif
#else
	(void)restored;
#endif
	return std::nullopt;
}
} // namespace TransmogEX::Wardrobe
