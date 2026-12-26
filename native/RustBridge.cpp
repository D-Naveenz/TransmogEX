#include "Utilities/Log.hpp"

#include <RED4ext/Api/v1/Sdk.hpp>

#if defined(TRANSMOGEX_RUST_FRAMEWORK)
#include "Locations/LocationRegistry.hpp"
#include "Wardrobe/PresetNative.hpp"
#include "Wardrobe/SaveSource.hpp"

// These adapter methods consume the existing REDscript frame ABI, including
// named out parameters. They register on the game-owned ScriptableSystem.
extern "C" void txex_register_framework(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk,
                                        const TransmogEX::Wardrobe::SaveSourceCallbacks* callbacks)
{
	TransmogEX::Utilities::Log::Initialize(handle, *sdk->logger);
	TransmogEX::Wardrobe::RegisterPresetNative();
#if TRANSMOGEX_SAVE_STREAM_PROBE
	TransmogEX::Wardrobe::SetSaveSourceCallbacks(*callbacks);
#else
	(void)callbacks;
#endif
	TransmogEX::Wardrobe::RegisterSaveSource(handle, *sdk);
	TransmogEX::Locations::RegisterLocationNative();
	TransmogEX::Utilities::Log::Write(TransmogEX::Utilities::LogLevel::Info, "TransmogEX initialized");
}
#elif defined(TRANSMOGEX_RUST_WASHROOM)
#include "Camera/InteractionCamera.hpp"

extern "C" void txex_register_washroom(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk,
                                       TransmogEX::Camera::CameraStep step)
{
	TransmogEX::Utilities::Log::Initialize(handle, *sdk->logger);
	TransmogEX::Camera::SetCameraStep(step);
	TransmogEX::Camera::RegisterInteractionCamera();
}
#endif
