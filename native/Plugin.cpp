#include <RED4ext/Common.hpp>
#include <RED4ext/Api/ApiVersion.hpp>
#include <RED4ext/Api/v1/EMainReason.hpp>
#include <RED4ext/Api/v1/PluginInfo.hpp>
#include <RED4ext/Api/v1/Runtime.hpp>
#include <RED4ext/Api/v1/Sdk.hpp>
#include <RED4ext/Api/v1/Version.hpp>

#include "ScriptCompatibility.hpp"
#include "ScriptDiagnostics.hpp"

RED4EXT_C_EXPORT std::uint32_t RED4EXT_CALL Supports()
{
    return RED4EXT_API_VERSION_1;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* info)
{
    info->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
    info->name = L"TransmogEX";
    info->author = L"Naveen Dharmathunga and TransmogEX contributors";
    info->version = RED4EXT_V1_SEMVER(
        TRANSMOGEX_VERSION_MAJOR, TRANSMOGEX_VERSION_MINOR, TRANSMOGEX_VERSION_PATCH);
    info->runtime = RED4EXT_V1_RUNTIME_VERSION_2_50;
}

RED4EXT_C_EXPORT bool RED4EXT_CALL Main(
    RED4ext::v1::PluginHandle handle, RED4ext::v1::EMainReason reason, const RED4ext::v1::Sdk* sdk)
{
    if (reason == RED4ext::v1::EMainReason::Load)
    {
        sdk->logger->Info(handle, "TransmogEX initialized");
        TransmogEX::RegisterScriptCompatibility();
        TransmogEX::RegisterScriptDiagnostics(handle, *sdk->logger);
    }

    return true;
}
