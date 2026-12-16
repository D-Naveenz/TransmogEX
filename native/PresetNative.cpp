#include "PresetNative.hpp"
#include "PresetCatalog.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/Natives/Generated/game/ScriptableSystem.hpp>
#include <RED4ext/Scripting/Utils.hpp>

namespace TransmogEX
{
namespace
{
RED4ext::v1::PluginHandle pluginHandle{};
const RED4ext::v1::Logger* logger{};

void ValidateModId(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, std::int64_t)
{
    RED4ext::CString id;
    RED4ext::GetParameter(frame, &id);
    ++frame->code;
    if (result)
        *result = IsValidModId({id.c_str(), id.Length()});
}

void CheckPart(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, std::int64_t)
{
    RED4ext::ItemID item{};
    RED4ext::TweakDBID slot{};
    RED4ext::GetParameter(frame, &item);
    RED4ext::GetParameter(frame, &slot);
    ++frame->code;
    if (result)
        *result = item.IsValid() && slot.IsValid();
}

void ReportHandoff(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, std::int64_t)
{
    std::int32_t count = 0;
    std::int32_t checked = 0;
    std::int32_t invalid = 0;
    RED4ext::GetParameter(frame, &count);
    RED4ext::GetParameter(frame, &checked);
    RED4ext::GetParameter(frame, &invalid);
    ++frame->code;
    logger->InfoF(pluginHandle, "Read-only Equipment-EX handoff: %d outfits, %d parts, %d invalid parts.",
                  count, checked, invalid);
}

void RegisterMembers()
{
    auto* rtti = RED4ext::CRTTISystem::Get();
    auto* systemClass = rtti->GetClass(RED4ext::game::ScriptableSystem::NAME);
    if (!systemClass)
    {
        logger->Error(pluginHandle, "Could not register the preset handoff methods on ScriptableSystem.");
        return;
    }
    const RED4ext::CBaseFunction::Flags nativeFlags = {.isNative = true};

    auto validate = RED4ext::CClassFunction::Create(
        systemClass, "TXEX_ValidateModId", "TXEX_ValidateModId", ValidateModId);
    validate->flags = nativeFlags;
    validate->AddParam("String", "id");
    validate->SetReturnType("Bool");
    systemClass->RegisterFunction(validate);

    auto part = RED4ext::CClassFunction::Create(
        systemClass, "TXEX_CheckPresetPart", "TXEX_CheckPresetPart", CheckPart);
    part->flags = nativeFlags;
    const RED4ext::CName itemIdType = rtti->GetType("gameItemID") ? "gameItemID" : "ItemID";
    part->AddParam(itemIdType, "item");
    part->AddParam("TweakDBID", "slot");
    part->SetReturnType("Bool");
    systemClass->RegisterFunction(part);

    auto report = RED4ext::CClassFunction::Create(
        systemClass, "TXEX_ReportPresetHandoff", "TXEX_ReportPresetHandoff", ReportHandoff);
    report->flags = nativeFlags;
    report->AddParam("Int32", "count");
    report->AddParam("Int32", "checked");
    report->AddParam("Int32", "invalid");
    systemClass->RegisterFunction(report);
}
}

void RegisterPresetNative(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk& sdk)
{
    pluginHandle = handle;
    logger = sdk.logger;
    RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterMembers);
}
}
