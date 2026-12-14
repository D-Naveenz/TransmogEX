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
    // Decode the VM's String argument into an SDK-owned CString. The logger consumes it during this call.
    RED4ext::CString message;
    RED4ext::GetParameter(frame, &message);
    ++frame->code; // Consume the ParamEnd marker left after the argument.

    pluginLogger->Info(pluginHandle, message.c_str());
}

void RED4EXT_CALL RegisterDiagnosticsFunction()
{
    // The names and parameter type must match the REDscript declaration when the VM links the call.
    auto function = RED4ext::CGlobalFunction::Create(
        "TransmogEX.Diagnostics.WriteNativeLog", "TransmogEX.Diagnostics.WriteNativeLog", &WriteNativeLog);
    function->flags = {.isNative = true, .isStatic = true};
    function->AddParam("String", "message");
    RED4ext::CRTTISystem::Get()->RegisterFunction(function);
}
}

void TransmogEX::RegisterScriptDiagnostics(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Logger& logger)
{
    // The loader owns the logger. Register the bridge after the VM's built-in String type is available.
    pluginHandle = handle;
    pluginLogger = &logger;
    RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterDiagnosticsFunction);
}
