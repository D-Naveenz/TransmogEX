#include "PresetNative.hpp"
#include "PresetCatalog.hpp"
#include "Utilities/Log.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/Natives/Generated/game/ScriptableSystem.hpp>
#include <RED4ext/Scripting/Utils.hpp>

#include <bit>
#include <atomic>
#include <algorithm>
#include <chrono>
#include <initializer_list>

namespace TransmogEX::Wardrobe
{
namespace
{
using Utilities::Log;
using Utilities::LogLevel;
thread_local std::optional<OutfitSnapshot> migrationInput;
thread_local std::optional<OutfitSnapshot> migrationResult;
thread_local bool migrationInvalid = false;
std::atomic_uint32_t nextSession{};
std::atomic_uint32_t nextTransaction{};
thread_local std::uint32_t transaction{};
enum class CatalogOperation { Migration, Restore, Uninstall };
thread_local CatalogOperation operation{};
thread_local bool backupVerified{};
thread_local std::chrono::steady_clock::time_point transactionStarted;

const char* YesNo(bool value) { return value ? "yes" : "no"; }

const char* OperationName()
{
    switch (operation)
    {
    case CatalogOperation::Migration: return "migration";
    case CatalogOperation::Restore: return "catalog_restore";
    case CatalogOperation::Uninstall: return "uninstall";
    }
    return "unknown";
}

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

std::string NewCatalogId()
{
    const auto stamp = std::chrono::system_clock::now().time_since_epoch().count();
    return "TXEX-" + std::to_string(stamp) + "-" + std::to_string(GetCurrentProcessId()) + "-" +
           std::to_string(transaction);
}

template<CatalogOperation requested>
void BeginCatalogSnapshot(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, const RED4ext::rtti::IType*)
{
    bool active{};
    RED4ext::CName activeName, catalogId;
    std::int32_t saveVersion{}, gameVersion{};
    ReadArgs(frame, active, activeName, catalogId, saveVersion, gameVersion);
    if (!result)
        return;
    *result = false;
    migrationInput.reset();
    migrationResult.reset();
    migrationInvalid = false;
    transaction = ++nextTransaction;
    transactionStarted = std::chrono::steady_clock::now();
    operation = requested;
    backupVerified = false;
    Log::Write(LogLevel::Info, "session=%u preset_tx=%u phase=begin operation=%s active=%s named=%s", nextSession.load(), transaction,
                  OperationName(), YesNo(active), YesNo(activeName.hash != 0));
    try
    {
        const auto cache = GetPresetCache();
        if (cache.empty())
        {
            Log::Write(LogLevel::Error, "preset_tx=%u phase=begin result=rejected reason=cache_path_unavailable", transaction);
            return;
        }
        const auto id = catalogId.hash ? ReadName(catalogId) : NewCatalogId();
        if (id.size() <= 5 || id.size() > 80 || !id.starts_with("TXEX-") ||
            !std::ranges::all_of(std::string_view(id).substr(5), [](char c) {
                return (c >= '0' && c <= '9') || c == '-';
            }))
        {
            Log::Write(LogLevel::Warning, "preset_tx=%u phase=begin result=rejected reason=invalid_catalog_id", transaction);
            return;
        }
        migrationInput.emplace();
        migrationInput->catalogId = id;
        migrationInput->saveVersion = saveVersion > 0 ? static_cast<std::uint32_t>(saveVersion) : 0;
        migrationInput->gameVersion = gameVersion > 0 ? static_cast<std::uint32_t>(gameVersion) : 0;
        migrationInput->active = active;
        migrationInput->activePreset = ReadName(activeName);
        *result = !activeName.hash || !migrationInput->activePreset.empty();
        if (!*result)
        {
            Log::Write(LogLevel::Warning, "preset_tx=%u phase=begin result=rejected reason=unresolved_active_name", transaction);
            migrationInput.reset();
        }
    }
    catch (const std::exception&)
    {
        migrationInput.reset();
        Log::Write(LogLevel::Error, "preset_tx=%u phase=begin result=failed reason=snapshot_exception", transaction);
    }
}

void AddMigrationOutfit(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    RED4ext::CName name, title, owner, credential;
    float timestamp{};
    ReadArgs(frame, name, title, owner, credential, timestamp);
    if (!migrationInput)
        return;
    try
    {
        auto ownerText = ReadName(owner);
        auto presetName = ReadName(name);
        if (presetName.empty() || (owner.hash && ownerText.empty()))
        {
            migrationInvalid = true;
            Log::Write(LogLevel::Warning, "preset_tx=%u phase=collect result=invalid reason=unresolved_preset_identity index=%zu",
                          transaction, migrationInput->outfits.size());
        }
        migrationInput->outfits.push_back({std::move(presetName), ReadName(title), std::move(ownerText),
            credential.hash, {}, {}, std::bit_cast<std::uint32_t>(timestamp)});
    }
    catch (const std::exception&)
    {
        migrationInvalid = true;
        Log::Write(LogLevel::Warning, "preset_tx=%u phase=collect result=invalid reason=outfit_exception", transaction);
    }
}

void AddMigrationPart(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    bool active{};
    RED4ext::ItemID item{};
    RED4ext::TweakDBID slot{};
    ReadArgs(frame, active, item, slot);
    if (!migrationInput)
        return;
    if (!item.IsValid() || !slot.IsValid() || (!active && migrationInput->outfits.empty()))
    {
        if (!migrationInvalid)
            Log::Write(LogLevel::Warning, "preset_tx=%u phase=collect result=invalid item_valid=%s slot_valid=%s active_part=%s",
                          transaction, YesNo(item.IsValid()), YesNo(slot.IsValid()), YesNo(active));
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
        Log::Write(LogLevel::Warning, "preset_tx=%u phase=collect result=invalid reason=part_exception", transaction);
    }
}

void AddSnapshotAlias(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    RED4ext::CName alias;
    ReadArgs(frame, alias);
    if (!migrationInput || migrationInput->outfits.empty())
        return;
    try
    {
        auto name = ReadName(alias);
        if (name.empty())
            migrationInvalid = true;
        else
            migrationInput->outfits.back().aliases.push_back(std::move(name));
    }
    catch (const std::exception&)
    {
        migrationInvalid = true;
    }
}

template<CatalogOperation requested>
void PrepareCatalogSnapshot(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, const RED4ext::rtti::IType*)
{
    ++frame->code;
    if (!result)
        return;
    *result = false;
    if (!migrationInput || migrationInvalid)
    {
        Log::Write(LogLevel::Warning, "preset_tx=%u phase=prepare result=rejected reason=invalid_snapshot", transaction);
        return;
    }
    try
    {
        std::size_t parts{}, reserved{};
        for (const auto& outfit : migrationInput->outfits)
        {
            parts += outfit.parts.size();
            reserved += !outfit.reservedBy.empty();
        }
        Log::Write(LogLevel::Info, "preset_tx=%u phase=prepare outfits=%zu reserved=%zu parts=%zu active_parts=%zu",
                      transaction, migrationInput->outfits.size(), reserved, parts, migrationInput->activeParts.size());
        const auto cache = GetPresetCache();
        if (cache.empty())
        {
            Log::Write(LogLevel::Error, "preset_tx=%u phase=backup result=failed reason=cache_path_unavailable", transaction);
            return;
        }
        const auto directory = cache / migrationInput->catalogId;
        std::filesystem::create_directories(directory);
        const auto* prefix = requested == CatalogOperation::Migration ? "original-" :
            requested == CatalogOperation::Restore ? "restore-" : "uninstall-";
        const auto backup = directory / (prefix + NewCatalogId() + ".txex");
        if constexpr (requested == CatalogOperation::Migration)
        {
            migrationResult = PreparePresetMigration(*migrationInput, backup);
            *result = migrationResult.has_value();
        }
        else if constexpr (requested == CatalogOperation::Uninstall)
        {
            migrationResult = PreparePresetUninstall(*migrationInput, backup);
            *result = migrationResult.has_value();
        }
        else
        {
            *result = WriteVerifiedPresetBackup(backup, *migrationInput);
        }
        if (!*result)
        {
            Log::Write(LogLevel::Error, "preset_tx=%u phase=prepare result=failed reason=conversion_or_backup_verification",
                           transaction);
            return;
        }
        backupVerified = true;
        Log::Write(LogLevel::Info, "preset_tx=%u phase=backup catalog_id=%s save_version=%u game_version=%u",
                   transaction, migrationInput->catalogId.c_str(), migrationInput->saveVersion, migrationInput->gameVersion);
        Log::Info(L"preset_tx=%u phase=backup result=verified path=%ls", transaction, backup.c_str());
        if constexpr (requested == CatalogOperation::Migration)
        {
            std::size_t renamed{};
            for (std::size_t index = 0; index < migrationResult->outfits.size(); ++index)
                renamed += migrationResult->outfits[index].name != migrationInput->outfits[index].name;
            Log::Write(LogLevel::Info, "preset_tx=%u phase=convert result=prepared outfits=%zu renamed=%zu",
                          transaction, migrationResult->outfits.size(), renamed);
        }
        else if constexpr (requested == CatalogOperation::Uninstall)
        {
            Log::Write(LogLevel::Info, "preset_tx=%u phase=convert result=prepared outfits=%zu removed=%zu deactivate=%s",
                       transaction, migrationResult->outfits.size(),
                       migrationInput->outfits.size() - migrationResult->outfits.size(),
                       YesNo(migrationInput->active && !migrationResult->active));
        }
    }
    catch (const std::filesystem::filesystem_error& error)
    {
        Log::Write(LogLevel::Error, "preset_tx=%u phase=backup result=failed reason=filesystem_error code=%d",
                       transaction, error.code().value());
    }
    catch (const std::exception&)
    {
        Log::Write(LogLevel::Error, "preset_tx=%u phase=prepare result=failed reason=exception", transaction);
    }
}

void MigrationName(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, RED4ext::CName* result, const RED4ext::rtti::IType*)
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

void PreparedCatalogId(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, RED4ext::CName* result, const RED4ext::rtti::IType*)
{
    ++frame->code;
    if (result)
        *result = backupVerified && migrationInput ? RED4ext::CNamePool::Add(migrationInput->catalogId.c_str())
                                                   : RED4ext::CName{};
}

void UninstallDeactivatesOutfit(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, const RED4ext::rtti::IType*)
{
    ++frame->code;
    if (result)
        *result = operation == CatalogOperation::Uninstall && migrationInput && migrationResult &&
                  migrationInput->active && !migrationResult->active;
}

void EndMigration(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    bool committed{};
    ReadArgs(frame, committed);
    const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now() - transactionStarted).count();
    const auto level = committed ? LogLevel::Info : LogLevel::Warning;
    Log::Write(level, "preset_tx=%u phase=end operation=%s result=%s backup_verified=%s elapsed_ms=%lld", transaction,
        OperationName(), committed ? "committed" : "aborted",
        YesNo(backupVerified), static_cast<long long>(elapsed));
    migrationInput.reset();
    migrationResult.reset();
}

void ValidateModId(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, const RED4ext::rtti::IType*)
{
    RED4ext::CString id;
    RED4ext::GetParameter(frame, &id);
    ++frame->code;
    if (result)
        *result = IsValidModId({id.c_str(), id.Length()});
}

void DeriveReservedPresetName(RED4ext::IScriptable*, RED4ext::CStackFrame* frame,
                              RED4ext::CName* result, const RED4ext::rtti::IType*)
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
        Log::Write(LogLevel::Error, "Could not derive the reserved preset name.");
    }
}

void CheckPart(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* result, const RED4ext::rtti::IType*)
{
    RED4ext::ItemID item{};
    RED4ext::TweakDBID slot{};
    RED4ext::GetParameter(frame, &item);
    RED4ext::GetParameter(frame, &slot);
    ++frame->code;
    if (result)
        *result = item.IsValid() && slot.IsValid();
}

void ReportHandoff(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    std::int32_t count = 0;
    std::int32_t checked = 0;
    std::int32_t invalid = 0;
    RED4ext::GetParameter(frame, &count);
    RED4ext::GetParameter(frame, &checked);
    RED4ext::GetParameter(frame, &invalid);
    ++frame->code;
    Log::Write(LogLevel::Info, "Read-only Equipment-EX handoff: %d outfits, %d parts, %d invalid parts.",
                  count, checked, invalid);
}

void ReportSavedCatalog(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    std::int32_t count{};
    bool migrated{}, initialized{};
    RED4ext::CName catalogId;
    std::int32_t schema{};
    ReadArgs(frame, count, migrated, initialized, catalogId, schema);
    const auto* id = catalogId.hash ? RED4ext::CNamePool::Get(catalogId) : nullptr;
    Log::Write(LogLevel::Info, "session=%u event=catalog_state saved_outfits=%d migrated=%s initialized=%s catalog_id=%s schema=%d",
                  nextSession.load(), count, YesNo(migrated), YesNo(initialized), id ? id : "none", schema);
}

void ReportCatalogSession(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    bool restored{};
    std::int32_t saveVersion{}, gameVersion{};
    ReadArgs(frame, restored, saveVersion, gameVersion);
    const auto session = ++nextSession;
    if (restored)
        Log::Write(LogLevel::Info, "session=%u event=session_ready source=save save_version=%d game_version=%d",
                      session, saveVersion, gameVersion);
    else
        Log::Write(LogLevel::Info, "session=%u event=session_ready source=unreported", session);
}

void LogCatalogStep(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, void*, const RED4ext::rtti::IType*)
{
    RED4ext::CName event;
    std::int32_t severity{}, input{}, output{};
    ReadArgs(frame, event, severity, input, output);
    const auto* label = event.hash ? RED4ext::CNamePool::Get(event) : nullptr;
    const auto level = severity == 2 ? LogLevel::Error : severity == 1 ? LogLevel::Warning : LogLevel::Info;
    Log::Write(level, "session=%u event=%s input=%d output=%d", nextSession.load(),
        label ? label : "catalog_event_unknown", input, output);
}

void RegisterMembers()
{
    auto* rtti = RED4ext::CRTTISystem::Get();
    auto* systemClass = rtti->GetClass(RED4ext::game::ScriptableSystem::NAME);
    if (!systemClass)
    {
        Log::Write(LogLevel::Error, "Could not register the preset handoff methods on ScriptableSystem.");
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
    const std::initializer_list<std::pair<const char*, const char*>> snapshotParams{
        {"Bool", "active"}, {"CName", "activeName"}, {"CName", "catalogId"},
        {"Int32", "saveVersion"}, {"Int32", "gameVersion"}};
    addMigrationMethod("TXEX_BeginMigration", BeginCatalogSnapshot<CatalogOperation::Migration>, "Bool", snapshotParams);
    addMigrationMethod("TXEX_BeginCatalogBackup", BeginCatalogSnapshot<CatalogOperation::Restore>, "Bool", snapshotParams);
    addMigrationMethod("TXEX_BeginUninstall", BeginCatalogSnapshot<CatalogOperation::Uninstall>, "Bool", snapshotParams);
    addMigrationMethod("TXEX_AddMigrationOutfit", AddMigrationOutfit, nullptr,
        {{"CName", "name"}, {"CName", "title"}, {"CName", "owner"}, {"CName", "credential"}, {"Float", "timestamp"}});
    addMigrationMethod("TXEX_AddMigrationPart", AddMigrationPart, nullptr,
        {{"Bool", "active"}, {rtti->GetType("gameItemID") ? "gameItemID" : "ItemID", "item"}, {"TweakDBID", "slot"}});
    addMigrationMethod("TXEX_AddSnapshotAlias", AddSnapshotAlias, nullptr, {{"CName", "alias"}});
    addMigrationMethod("TXEX_PrepareMigration", PrepareCatalogSnapshot<CatalogOperation::Migration>, "Bool", {});
    addMigrationMethod("TXEX_PrepareCatalogBackup", PrepareCatalogSnapshot<CatalogOperation::Restore>, "Bool", {});
    addMigrationMethod("TXEX_PrepareUninstall", PrepareCatalogSnapshot<CatalogOperation::Uninstall>, "Bool", {});
    addMigrationMethod("TXEX_UninstallDeactivatesOutfit", UninstallDeactivatesOutfit, "Bool", {});
    addMigrationMethod("TXEX_ReportSavedCatalog", ReportSavedCatalog, nullptr,
        {{"Int32", "count"}, {"Bool", "migrated"}, {"Bool", "initialized"},
         {"CName", "catalogId"}, {"Int32", "schema"}});
    addMigrationMethod("TXEX_ReportCatalogSession", ReportCatalogSession, nullptr,
        {{"Bool", "restored"}, {"Int32", "saveVersion"}, {"Int32", "gameVersion"}});
    addMigrationMethod("TXEX_LogCatalogStep", LogCatalogStep, nullptr,
        {{"CName", "event"}, {"Int32", "severity"}, {"Int32", "input"}, {"Int32", "output"}});
    addMigrationMethod("TXEX_MigrationName", MigrationName, "CName", {{"Int32", "index"}});
    addMigrationMethod("TXEX_PreparedCatalogId", PreparedCatalogId, "CName", {});
    addMigrationMethod("TXEX_EndMigration", EndMigration, nullptr, {{"Bool", "committed"}});
    addMigrationMethod("TXEX_DeriveReservedPresetName", DeriveReservedPresetName, "CName",
        {{"CName", "owner"}, {"CName", "title"}});
}
}

void RegisterPresetNative()
{
    RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterMembers);
}
}
