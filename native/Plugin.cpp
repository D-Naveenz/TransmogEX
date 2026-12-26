#include <RED4ext/Common.hpp>
#include <RED4ext/Api/ApiVersion.hpp>
#include <RED4ext/Api/v1/EMainReason.hpp>
#include <RED4ext/Api/v1/PluginInfo.hpp>
#include <RED4ext/Api/v1/Runtime.hpp>
#include <RED4ext/Api/v1/Sdk.hpp>
#include <RED4ext/Api/v1/Version.hpp>

#include "Utilities/Log.hpp"
#include "Camera/InteractionCamera.hpp"
#include "Locations/LocationRegistry.hpp"
#include "Wardrobe/PresetNative.hpp"
#include "Wardrobe/SaveSource.hpp"

using TransmogEX::Utilities::Log;
using TransmogEX::Utilities::LogLevel;

RED4EXT_C_EXPORT std::uint32_t RED4EXT_CALL Supports()
{
	return RED4EXT_API_VERSION_1;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo *info)
{
	info->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
	info->name = L"TransmogEX";
	info->author = L"Naveen Dharmathunga and TransmogEX contributors";
#if TRANSMOGEX_ALPHA_NUMBER > 0
	info->version = RED4EXT_V1_SEMVER_EX(
	    TRANSMOGEX_VERSION_MAJOR, TRANSMOGEX_VERSION_MINOR, TRANSMOGEX_VERSION_PATCH,
	    RED4EXT_V1_SEMVER_PRERELEASE_TYPE_ALPHA, TRANSMOGEX_ALPHA_NUMBER);
#else
	info->version = RED4EXT_V1_SEMVER(
	    TRANSMOGEX_VERSION_MAJOR, TRANSMOGEX_VERSION_MINOR, TRANSMOGEX_VERSION_PATCH);
#endif
	info->runtime = RED4EXT_V1_RUNTIME_VERSION_2_51;
}

RED4EXT_C_EXPORT bool RED4EXT_CALL Main(
    RED4ext::v1::PluginHandle handle, RED4ext::v1::EMainReason reason, const RED4ext::v1::Sdk *sdk)
{
	if (reason == RED4ext::v1::EMainReason::Load)
	{
		Log::Initialize(handle, *sdk->logger);
		if (!sdk->scripts->Add(handle, L"Scripts"))
		{
			Log::Write(LogLevel::Error, "Could not register the Scripts directory beside TransmogEX.dll.");
			return false;
		}

		TransmogEX::Wardrobe::RegisterPresetNative();
		TransmogEX::Wardrobe::RegisterSaveSource(handle, *sdk);
		TransmogEX::Locations::RegisterLocationNative();
		TransmogEX::Camera::RegisterInteractionCamera();
		Log::Write(LogLevel::Info, "TransmogEX initialized");
	}

	return true;
}
