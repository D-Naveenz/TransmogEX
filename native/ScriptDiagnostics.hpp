#pragma once

#include <RED4ext/Api/v1/Logger.hpp>

namespace TransmogEX
{
	void RegisterScriptDiagnostics(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Logger& logger);
}
