#include "InteractionCamera.hpp"
#include "Utilities/Log.hpp"
#include "Utilities/NativeFrame.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/Natives/Generated/game/ScriptableSystem.hpp>
#include <RED4ext/Scripting/Utils.hpp>

namespace TransmogEX::Camera
{
namespace
{
using namespace RED4ext;

#if defined(TRANSMOGEX_RUST_WASHROOM)
CameraStep cameraStep{};
#endif

void AdvanceView(IScriptable *, CStackFrame *frame, float *result, Utilities::NativeCallContext)
{
	std::int32_t axis{};
	float current{}, direction{}, elapsed{};
	GetParameter(frame, &axis);
	GetParameter(frame, &current);
	GetParameter(frame, &direction);
	GetParameter(frame, &elapsed);
	++frame->code;
	if (result)
#if defined(TRANSMOGEX_RUST_WASHROOM)
		*result = cameraStep(axis, current, direction, elapsed);
#else
		*result = Advance(static_cast<Axis>(axis), current, direction, elapsed);
#endif
}

void RegisterMembers()
{
	auto *type = CRTTISystem::Get()->GetClass(game::ScriptableSystem::NAME);
	if (!type)
	{
		Utilities::Log::Write(Utilities::LogLevel::Error, "Could not register interaction camera bindings.");
		return;
	}

	auto *advance = CClassFunction::Create(type, "TXEX_AdvanceInteractionCamera", "TXEX_AdvanceInteractionCamera", AdvanceView);
	advance->flags = {.isNative = true};
	advance->AddParam("Int32", "axis");
	advance->AddParam("Float", "current");
	advance->AddParam("Float", "direction");
	advance->AddParam("Float", "elapsed");
	advance->SetReturnType("Float");
	type->RegisterFunction(advance);
}
} // namespace

#if defined(TRANSMOGEX_RUST_WASHROOM)
void SetCameraStep(CameraStep step)
{
	cameraStep = step;
}
#endif

void RegisterInteractionCamera()
{
	RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterMembers);
}
} // namespace TransmogEX::Camera
