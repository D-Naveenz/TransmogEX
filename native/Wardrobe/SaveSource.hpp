#pragma once

#include <RED4ext/Api/v1/PluginHandle.hpp>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>

namespace RED4ext::v1 { struct Sdk; }

namespace TransmogEX::Wardrobe
{
#if defined(TRANSMOGEX_RUST_FRAMEWORK)
	struct SaveSourceCallbacks
	{
		std::uint64_t (*begin)();
		bool (*complete)(std::uint64_t attempt, bool succeeded, const char *hash, std::size_t length);
		bool (*take)(bool ready, bool restored, std::uint64_t *attempt, char *hash);
	};

#if TRANSMOGEX_SAVE_STREAM_PROBE
	void SetSaveSourceCallbacks(const SaveSourceCallbacks &callbacks);
#endif
#endif

	void RegisterSaveSource(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk& sdk);
	void ResetSaveSource();
	std::optional<std::string> ConsumeSaveFingerprint(bool restored);
}
