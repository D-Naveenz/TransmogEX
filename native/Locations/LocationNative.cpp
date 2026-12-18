#include "LocationRegistry.hpp"
#include "Utilities/Log.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/Natives/Generated/Quaternion.hpp>
#include <RED4ext/Scripting/Natives/Generated/game/ScriptableSystem.hpp>
#include <RED4ext/Scripting/Utils.hpp>

#include <initializer_list>

namespace TransmogEX::Locations
{
namespace
{
using namespace RED4ext;
Registry registry;

std::string ReadName(CName name)
{
	const auto *value = name.hash ? CNamePool::Get(name) : nullptr;
	return value ? value : "";
}

template <typename... Args>
void Read(CStackFrame *frame, Args &...args)
{
	(GetParameter(frame, &args), ...);
	++frame->code;
}

void Lookup(IScriptable *, CStackFrame *frame, bool *result, const rtti::IType *)
{
	CName owner, group, key;
	std::int32_t *kind{};
	Vector4 *position{};
	Quaternion *orientation{};
	CName *node{};
	Read(frame, owner, group, key, kind, position, orientation, node);
	if (!result)
		return;
	*result = false;
	if (!kind || !position || !orientation || !node)
		return;
	try
	{
		const auto location = registry.Find(ReadName(owner), ReadName(group), ReadName(key));
		if (!location)
			return;
		*node = location->node.empty() ? CName{} : CNamePool::Add(location->node.c_str());
		*kind = static_cast<std::int32_t>(location->kind);
		const auto &p = location->position;
		const auto &q = location->orientation;
		*position = Vector4{p[0], p[1], p[2], 1};
		*orientation = Quaternion{q[0], q[1], q[2], q[3]};
		*result = true;
	}
	catch (...)
	{
		Utilities::Log::Write(Utilities::LogLevel::Error, "Location lookup failed.");
	}
}

void Keys(IScriptable *, CStackFrame *frame, DynArray<CName> *result, const rtti::IType *)
{
	CName owner, group;
	Read(frame, owner, group);
	if (!result)
		return;
	result->Clear();
	if (!group.hash)
		return;
	try
	{
		for (const auto &location : registry.List(ReadName(owner), ReadName(group)))
			result->PushBack(CNamePool::Add(location.key.c_str()));
	}
	catch (...)
	{
		result->Clear();
		Utilities::Log::Write(Utilities::LogLevel::Error, "Location enumeration failed.");
	}
}

void Add(IScriptable *, CStackFrame *frame, std::int32_t *result, const rtti::IType *)
{
	CName owner, group, key, node, credential;
	std::int32_t kind{};
	Vector4 position;
	Quaternion rotation;
	Read(frame, owner, group, key, kind, position, rotation, node, credential);
	if (!result)
		return;
	*result = 0;
	try
	{
		*result = static_cast<std::int32_t>(registry.Register({ReadName(owner), ReadName(group), ReadName(key), static_cast<Kind>(kind), {position.X, position.Y, position.Z}, {rotation.i, rotation.j, rotation.k, rotation.r}, ReadName(node)}, credential.hash));
	}
	catch (...)
	{
		Utilities::Log::Write(Utilities::LogLevel::Error, "Location registration failed.");
	}
}

void RegisterMembers()
{
	auto *type = CRTTISystem::Get()->GetClass(game::ScriptableSystem::NAME);
	if (!type)
	{
		Utilities::Log::Write(Utilities::LogLevel::Error, "Could not register location bindings.");
		return;
	}
	using Param = std::pair<const char *, const char *>;
	auto add = [type](const char *name, auto callback, const char *result, std::initializer_list<Param> params)
	{
		auto *function = CClassFunction::Create(type, name, name, callback);
		function->flags = {.isNative = true};
		for (const auto &[paramType, paramName] : params)
			function->AddParam(paramType, paramName);
		function->SetReturnType(result);
		type->RegisterFunction(function);
	};
	auto *lookup = CClassFunction::Create(type, "TXEX_ReadLocation", "TXEX_ReadLocation", Lookup);
	lookup->flags = {.isNative = true};
	lookup->AddParam("CName", "owner");
	lookup->AddParam("CName", "group");
	lookup->AddParam("CName", "key");
	lookup->AddParam("Int32", "kind", true);
	lookup->AddParam("Vector4", "position", true);
	lookup->AddParam("Quaternion", "orientation", true);
	lookup->AddParam("CName", "node", true);
	lookup->SetReturnType("Bool");
	type->RegisterFunction(lookup);
	add("TXEX_LocationKeys", Keys, "array:CName", {{"CName", "owner"}, {"CName", "group"}});
	add("TXEX_RegisterLocation", Add, "Int32", {{"CName", "owner"}, {"CName", "group"}, {"CName", "key"}, {"Int32", "kind"}, {"Vector4", "position"}, {"Quaternion", "orientation"}, {"CName", "node"}, {"CName", "credential"}});
}
} // namespace

void RegisterLocationNative()
{
	RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterMembers);
}
} // namespace TransmogEX::Locations
