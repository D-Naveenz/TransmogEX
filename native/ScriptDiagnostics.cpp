#include "ScriptDiagnostics.hpp"

#include <RED4ext/CString.hpp>
#include <RED4ext/RTTISystem.hpp>
#include <RED4ext/Scripting/Utils.hpp>

namespace
{
const RED4ext::v1::Logger* pluginLogger{};
RED4ext::v1::PluginHandle pluginHandle{};

void WriteNativeLog(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, std::int64_t)
{
    RED4ext::CString message;
    RED4ext::GetParameter(frame, &message);
    ++frame->code; // Skip ParamEnd.

    pluginLogger->Info(pluginHandle, message.c_str());
}

void RED4EXT_CALL RegisterDiagnosticsFunction()
{
    auto function = RED4ext::CGlobalFunction::Create(
        "TransmogEX.Diagnostics.WriteNativeLog", "TransmogEX.Diagnostics.WriteNativeLog", &WriteNativeLog);
    function->flags = {.isNative = true, .isStatic = true};
    function->AddParam("String", "message");
    RED4ext::CRTTISystem::Get()->RegisterFunction(function);
}
}

void TransmogEX::RegisterScriptDiagnostics(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Logger& logger)
{
    pluginHandle = handle;
    pluginLogger = &logger;
    RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterDiagnosticsFunction);
}
