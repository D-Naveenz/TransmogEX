#pragma once

#include <RED4ext/Api/v1/PluginHandle.hpp>
#include <optional>
#include <string>

namespace RED4ext::v1 { struct Sdk; }

namespace TransmogEX::Wardrobe
{
	void RegisterSaveSource(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk& sdk);
	void ResetSaveSource();
	std::optional<std::string> ConsumeSaveFingerprint(bool restored);
}
