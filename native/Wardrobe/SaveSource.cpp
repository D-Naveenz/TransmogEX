#include "SaveSource.hpp"
#include "PresetCatalog.hpp"
#include "Utilities/Log.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/Api/v1/Sdk.hpp>
#include <RED4ext/GameStates.hpp>
#include <RED4ext/Scripting/Natives/Generated/game/ScriptableSystemsContainer.hpp>
#include <algorithm>
#include <memory>
#include <mutex>
#include <ShlObj.h>
#include <utility>

namespace TransmogEX::Wardrobe
{
	namespace
	{
		using Utilities::Log;
		using Utilities::LogLevel;
		std::mutex sourceMutex;
		std::optional<std::string> pendingFingerprint;
		std::uint64_t loadAttempt{};

#if TRANSMOGEX_SAVE_STREAM_PROBE
		using Load = void (*)(RED4ext::game::IGameSystem*, const RED4ext::JobGroup&, bool&, void*);
		using GetSaveName = void (*)(void*, RED4ext::CString&);
		Load originalLoad{};
		RED4ext::v1::PluginHandle plugin;
		const RED4ext::v1::Sdk* loader{};
		bool registered{};

		std::optional<std::string> ReadSource(void* stream)
		{
			if (!stream)
				return std::nullopt;
			RED4ext::CString name;
			// Diagnostic probe only until the 2.51 save-stream ABI and every route are verified.
			const auto vtable = *static_cast<void***>(stream);
			reinterpret_cast<GetSaveName>(vtable[0x58 / sizeof(void*)])(stream, name);
			std::string_view slot(name.c_str(), name.Length());
			constexpr std::string_view suffix = "/sav.dat";
			if (slot.ends_with(suffix) || slot.ends_with("\\sav.dat"))
				slot.remove_suffix(suffix.size());
			const auto dash = slot.find_last_of('-');
			if (slot.size() > 80 || dash == slot.npos || dash == 0 || dash + 1 == slot.size() ||
				!std::ranges::all_of(slot.substr(0, dash), [](char c) {
					return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
				}) ||
				!std::ranges::all_of(slot.substr(dash + 1), [](char c) { return c >= '0' && c <= '9'; }))
				return std::nullopt;
			PWSTR directory{};
			const auto result = SHGetKnownFolderPath(FOLDERID_SavedGames, 0, nullptr, &directory);
			const std::unique_ptr<wchar_t, decltype(&CoTaskMemFree)> root(directory, CoTaskMemFree);
			if (FAILED(result) || !root)
				return std::nullopt;
			const auto base = std::filesystem::canonical(std::filesystem::path(root.get()) /
				"CD Projekt Red" / "Cyberpunk 2077");
			const auto selected = std::filesystem::canonical(base / slot / "sav.dat");
			if (selected != base / slot / "sav.dat")
				return std::nullopt;
			auto fingerprint = FingerprintSave(selected);
			if (fingerprint)
				Log::Write(LogLevel::Info, "preset_source phase=stream slot=%.*s fingerprint=%s",
					static_cast<int>(slot.size()), slot.data(), fingerprint->c_str());
			return fingerprint;
		}

		void OnLoad(RED4ext::game::IGameSystem* system, const RED4ext::JobGroup& jobs, bool& success, void* stream)
		{
			std::uint64_t attempt;
			{
				const std::scoped_lock lock(sourceMutex);
				pendingFingerprint.reset();
				attempt = ++loadAttempt;
			}
			std::optional<std::string> fingerprint;
			try
			{
				fingerprint = ReadSource(stream);
			}
			catch (const std::exception&)
			{
				Log::Write(LogLevel::Warning, "preset_source phase=stream result=identity_unavailable");
			}
			originalLoad(system, jobs, success, stream);
			const std::scoped_lock lock(sourceMutex);
			if (success && loadAttempt == attempt)
				pendingFingerprint = std::move(fingerprint);
		}

		bool InstallHook(RED4ext::CGameApplication*)
		{
			if (registered)
				return true;
			const auto engine = RED4ext::CGameEngine::Get();
			const auto rtti = RED4ext::CRTTISystem::Get();
			if (!engine || !engine->framework || !engine->framework->gameInstance || !rtti)
				return false;
			const auto type = rtti->GetClass("gameScriptableSystemsContainer");
			const auto system = type ? engine->framework->gameInstance->GetSystem(type) : nullptr;
			if (!system)
				return false;
			const auto target = reinterpret_cast<void***>(system)[0][0x148 / sizeof(void*)];
			registered = loader->hooking->Attach(plugin, target, reinterpret_cast<void*>(&OnLoad),
				reinterpret_cast<void**>(&originalLoad));
			Log::Write(registered ? LogLevel::Info : LogLevel::Error, "preset_source phase=hook installed=%d", registered);
			return registered;
		}
#endif
	}

	void RegisterSaveSource(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk& sdk)
	{
#if TRANSMOGEX_SAVE_STREAM_PROBE
		plugin = handle;
		loader = &sdk;
		RED4ext::v1::GameState state{nullptr, &InstallHook, nullptr};
		sdk.gameStates->Add(handle, RED4ext::EGameStateType::Running, &state);
#else
		(void)handle;
		(void)sdk;
#endif
	}

	void ResetSaveSource()
	{
		const std::scoped_lock lock(sourceMutex);
		++loadAttempt;
		pendingFingerprint.reset();
	}

	std::optional<std::string> ConsumeSaveFingerprint(bool restored)
	{
		const std::scoped_lock lock(sourceMutex);
		auto observed = std::exchange(pendingFingerprint, std::nullopt);
		if (restored && observed)
			Log::Write(LogLevel::Info, "preset_source phase=session_ready fingerprint=%s", observed->c_str());
#if TRANSMOGEX_ENABLE_SAVE_RECOVERY
		if (restored)
			return observed;
#endif
		return std::nullopt;
	}
}
