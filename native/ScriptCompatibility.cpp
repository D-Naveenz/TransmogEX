#include "ScriptCompatibility.hpp"

#include <RED4ext/RTTISystem.hpp>
#include <RED4ext/Scripting/Stack.hpp>

namespace
{
void HasEquipmentExOutfitSystemType(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void* result, std::int64_t)
{
    // A zero-argument native call has only the VM's ParamEnd marker to consume.
    ++frame->code;

    if (result)
    {
        // A compiled class can outlive a gameplay session. The script facade separately checks the live system.
        auto* rtti = RED4ext::CRTTISystem::Get();
        *static_cast<bool*>(result) = rtti && rtti->GetClass("EquipmentEx.OutfitSystem") != nullptr;
    }
}

void RED4EXT_CALL RegisterCompatibilityFunction()
{
    // REDscript resolves this private native global by its fully qualified name.
    constexpr auto name = "TransmogEX.Compatibility.HasEquipmentExOutfitSystemType";
    auto* function = RED4ext::CGlobalFunction::Create(name, name, &HasEquipmentExOutfitSystemType);
    function->flags = {.isNative = true, .isStatic = true};
    function->SetReturnType("Bool");
    RED4ext::CRTTISystem::Get()->RegisterFunction(function);
}
}

void TransmogEX::RegisterScriptCompatibility()
{
    RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterCompatibilityFunction);
}
