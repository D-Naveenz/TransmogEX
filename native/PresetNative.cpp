#include "PresetNative.hpp"
#include "PresetCatalog.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/Natives/Generated/game/ScriptableSystem.hpp>
#include <RED4ext/Scripting/Utils.hpp>

#include <bit>
#include <chrono>
#include <initializer_list>

namespace TransmogEX
{
namespace
{
RED4ext::v1::PluginHandle pluginHandle{};
const RED4ext::v1::Logger* logger{};
thread_local std::optional<OutfitSnapshot> migrationInput;
thread_local std::optional<OutfitSnapshot> migrationResult;
thread_local bool migrationInvalid = false;

template <typename... Args>
void ReadArgs(RED4ext::CStackFrame* frame, Args&... args)
{
    (RED4ext::GetParameter(frame, &args), ...);
    ++frame->code;
}

std::string ReadName(RED4ext::CName name)
{
    if (!name.hash)
        return {};
    const auto* text = RED4ext::CNamePool::Get(name);
    return text ? text : "";
}

std::filesystem::path GetPresetCache()
{
    wchar_t executable[32768]{};
    const auto length = GetModuleFileNameW(nullptr, executable, ARRAYSIZE(executable));
    if (!length || length >= ARRAYSIZE(executable))
        return {};
    return std::filesystem::path(executable).parent_path().parent_path().parent_path() /
           "red4ext" / "plugins" / "TransmogEX" / "cache";
}

void BeginMigration(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, std::int64_t)
{
    bool active{};
    RED4ext::CName activeName;
    ReadArgs(frame, active, activeName);
    if (!result)
        return;
    *result = false;
    migrationInput.reset();
    migrationResult.reset();
    migrationInvalid = false;
    try
    {
        const auto cache = GetPresetCache();
        std::error_code error;
        if (cache.empty() || !std::filesystem::is_regular_file(cache.parent_path() / "preset-migration-enabled.txt", error))
            return;
        migrationInput.emplace();
        migrationInput->active = active;
        migrationInput->activePreset = ReadName(activeName);
        *result = !activeName.hash || !migrationInput->activePreset.empty();
    }
    catch (const std::exception&)
    {
        migrationInput.reset();
    }
}

void AddMigrationOutfit(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, std::int64_t)
{
    RED4ext::CName name, title, owner, credential;
    float timestamp{};
    ReadArgs(frame, name, title, owner, credential, timestamp);
    if (!migrationInput)
        return;
    try
    {
        auto ownerText = ReadName(owner);
        if (owner.hash && ownerText.empty())
            migrationInvalid = true;
        migrationInput->outfits.push_back({ReadName(name), ReadName(title), std::move(ownerText),
            credential.hash, {}, {}, std::bit_cast<std::uint32_t>(timestamp)});
    }
    catch (const std::exception&)
    {
        migrationInvalid = true;
    }
}

void AddMigrationPart(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, std::int64_t)
{
    bool active{};
    RED4ext::ItemID item{};
    RED4ext::TweakDBID slot{};
    ReadArgs(frame, active, item, slot);
    if (!migrationInput)
        return;
    if (!item.IsValid() || !slot.IsValid() || (!active && migrationInput->outfits.empty()))
    {
        migrationInvalid = true;
        return;
    }
    try
    {
        auto& parts = active ? migrationInput->activeParts : migrationInput->outfits.back().parts;
        parts.push_back({item.tdbid.value, item.rngSeed, item.uniqueCounter, item.structure, item.flags, slot.value});
    }
    catch (const std::exception&)
    {
        migrationInvalid = true;
    }
}

void PrepareMigration(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, std::int64_t)
{
    ++frame->code;
    if (!result)
        return;
    *result = false;
    if (!migrationInput || migrationInvalid)
        return;
    try
    {
        const auto cache = GetPresetCache();
        if (cache.empty())
            return;
        std::filesystem::create_directories(cache);
        const auto stamp = std::chrono::system_clock::now().time_since_epoch().count();
        const auto backup = cache / ("presets-" + std::to_string(stamp) + "-" +
                                     std::to_string(GetCurrentProcessId()) + ".txex");
        migrationResult = PreparePresetMigration(*migrationInput, backup);
        if (!migrationResult)
        {
            logger->Error(pluginHandle, "Preset migration stopped before commit. Conversion or backup verification failed.");
            return;
        }
        logger->InfoWF(pluginHandle, L"Verified preset migration backup: %ls", backup.c_str());
        *result = true;
    }
    catch (const std::exception&)
    {
        logger->Error(pluginHandle, "Preset migration could not prepare its backup.");
    }
}

void MigrationName(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, RED4ext::CName* result, std::int64_t)
{
    std::int32_t index{};
    ReadArgs(frame, index);
    if (!result)
        return;
    *result = RED4ext::CName{};
    if (!migrationResult)
        return;
    if (index == -1 && !migrationResult->activePreset.empty())
        *result = RED4ext::CNamePool::Add(migrationResult->activePreset.c_str());
    else if (index >= 0 && static_cast<std::size_t>(index) < migrationResult->outfits.size())
        *result = RED4ext::CNamePool::Add(migrationResult->outfits[index].name.c_str());
}

void EndMigration(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, std::int64_t)
{
    bool committed{};
    ReadArgs(frame, committed);
    if (committed)
        logger->Info(pluginHandle, "Preset migration applied to the loaded catalog.");
    else if (migrationResult)
        logger->Warn(pluginHandle, "Preset migration was prepared but the catalog replacement was rejected.");
    migrationInput.reset();
    migrationResult.reset();
}

void ValidateModId(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, std::int64_t)
{
    RED4ext::CString id;
    RED4ext::GetParameter(frame, &id);
    ++frame->code;
    if (result)
        *result = IsValidModId({id.c_str(), id.Length()});
}

void DeriveReservedPresetName(RED4ext::IScriptable*, RED4ext::CStackFrame* frame,
                              RED4ext::CName* result, std::int64_t)
{
    RED4ext::CName owner, title;
    ReadArgs(frame, owner, title);
    if (!result)
        return;
    *result = RED4ext::CName{};
    try
    {
        const auto modId = ReadName(owner);
        if (!IsValidModId(modId))
            return;
        const auto name = MakePresetName(ReadName(title), modId);
        if (name)
            *result = RED4ext::CNamePool::Add(name->c_str());
    }
    catch (...)
    {
        logger->Error(pluginHandle, "Could not derive the reserved preset name.");
    }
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

    auto addMigrationMethod = [systemClass, nativeFlags](const char* name, auto handler, const char* returnType,
                                                         std::initializer_list<std::pair<const char*, const char*>> params) {
        auto* function = RED4ext::CClassFunction::Create(systemClass, name, name, handler);
        function->flags = nativeFlags;
        if (returnType)
            function->SetReturnType(returnType);
        for (const auto& [type, parameter] : params)
            function->AddParam(type, parameter);
        systemClass->RegisterFunction(function);
    };
    addMigrationMethod("TXEX_BeginMigration", BeginMigration, "Bool", {{"Bool", "active"}, {"CName", "activeName"}});
    addMigrationMethod("TXEX_AddMigrationOutfit", AddMigrationOutfit, nullptr,
        {{"CName", "name"}, {"CName", "title"}, {"CName", "owner"}, {"CName", "credential"}, {"Float", "timestamp"}});
    addMigrationMethod("TXEX_AddMigrationPart", AddMigrationPart, nullptr,
        {{"Bool", "active"}, {rtti->GetType("gameItemID") ? "gameItemID" : "ItemID", "item"}, {"TweakDBID", "slot"}});
    addMigrationMethod("TXEX_PrepareMigration", PrepareMigration, "Bool", {});
    addMigrationMethod("TXEX_MigrationName", MigrationName, "CName", {{"Int32", "index"}});
    addMigrationMethod("TXEX_EndMigration", EndMigration, nullptr, {{"Bool", "committed"}});
    addMigrationMethod("TXEX_DeriveReservedPresetName", DeriveReservedPresetName, "CName",
        {{"CName", "owner"}, {"CName", "title"}});
}
}

void RegisterPresetNative(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk& sdk)
{
    pluginHandle = handle;
    logger = sdk.logger;
    RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterMembers);
}
}
