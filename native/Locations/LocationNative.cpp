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

template <typename T, auto Project>
void Lookup(IScriptable *, CStackFrame *frame, T *result, const rtti::IType *)
{
	CName owner, group, key;
	Read(frame, owner, group, key);
	if (!result)
		return;
	*result = T{};
	try
	{
		for (const auto &location : registry.List(ReadName(owner), ReadName(group)))
		{
			if (CName(location.key.c_str()) == key)
			{
				*result = Project(location);
				return;
			}
		}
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
	const std::initializer_list<Param> key{{"CName", "owner"}, {"CName", "group"}, {"CName", "key"}};
	add("TXEX_LocationKind", Lookup<std::int32_t, [](const Location &item)
	                                { return static_cast<std::int32_t>(item.kind); }>,
	    "Int32", key);
	add("TXEX_LocationPosition", Lookup<Vector4, [](const Location &item)
	                                    {
		                                    return Vector4{item.position[0], item.position[1], item.position[2], 1};
	                                    }>,
	    "Vector4", key);
	add("TXEX_LocationOrientation", Lookup<Quaternion, [](const Location &item)
	                                       {
		                                       return Quaternion{item.orientation[0], item.orientation[1], item.orientation[2], item.orientation[3]};
	                                       }>,
	    "Quaternion", key);
	add("TXEX_LocationNode", Lookup<CName, [](const Location &item)
	                                {
		                                return item.node.empty() ? CName{} : CNamePool::Add(item.node.c_str());
	                                }>,
	    "CName", key);
	add("TXEX_LocationKeys", Keys, "array:CName", {{"CName", "owner"}, {"CName", "group"}});
	add("TXEX_RegisterLocation", Add, "Int32", {{"CName", "owner"}, {"CName", "group"}, {"CName", "key"}, {"Int32", "kind"}, {"Vector4", "position"}, {"Quaternion", "orientation"}, {"CName", "node"}, {"CName", "credential"}});
}
} // namespace

void RegisterLocationNative()
{
	RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterMembers);
}
} // namespace TransmogEX::Locations
