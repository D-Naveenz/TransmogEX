//! Wardrobe VM bindings. Catalog assembly is synchronous and transactions
//! belong to the calling script thread. The save hook has its own shared state.

use std::{
    cell::RefCell,
    fs,
    io::Write,
    path::PathBuf,
    sync::atomic::{AtomicU32, Ordering::Relaxed},
    time::{Instant, SystemTime, UNIX_EPOCH},
};

use red4ext_rs::{
    NativeRepr, PluginOps, RttiSystem,
    types::{CName, RedString, TweakDbId},
};

use crate::{
    bindings::method,
    names::{intern, name},
    plugin::Framework,
    preset_backup as backup,
    presets::{self, Item, Outfit, Part, Snapshot},
    save_source,
};

// The 2.51 ItemID layout is record, seed, unique counter, structure and flags.
// Keep the raw bytes so unknown optional enum values survive backup and restore.
unsafe impl NativeRepr for Item {
    const NAME: &'static str = "gameItemID";
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
enum Operation {
    #[default]
    Migration,
    Uninstall,
    Recovery,
}

#[derive(Default)]
struct Transaction {
    input: Option<Snapshot>,
    result: Option<Snapshot>,
    invalid: bool,
    id: u32,
    started: Option<Instant>,
    operation: Operation,
    verified: bool,
    fingerprint: Option<String>,
    source: &'static str,
    exact: &'static str,
    linked: &'static str,
}

thread_local! { static TX: RefCell<Transaction> = RefCell::default(); }
static SESSION: AtomicU32 = AtomicU32::new(0);
static SEQUENCE: AtomicU32 = AtomicU32::new(0);

fn yes_no(flag: bool) -> &'static str {
    if flag { "yes" } else { "no" }
}

fn cache() -> Option<PathBuf> {
    let executable = std::env::current_exe().ok()?;
    Some(
        executable
            .ancestors()
            .nth(3)?
            .join("red4ext/plugins/TransmogEX/cache"),
    )
}

fn new_id(transaction: u32) -> String {
    let stamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    format!("TXEX-{stamp}-{}-{transaction}", std::process::id())
}

fn begin(
    operation: Operation,
    active: bool,
    active_name: CName,
    id: CName,
    save: i32,
    game: i32,
) -> bool {
    TX.with_borrow_mut(|tx| {
        let id_number = SEQUENCE.fetch_add(1, Relaxed) + 1;
        let id = if id == CName::undefined() {
            new_id(id_number)
        } else {
            name(id).into()
        };
        let fingerprint = tx.fingerprint.take();
        *tx = Transaction {
            operation,
            id: id_number,
            started: Some(Instant::now()),
            fingerprint,
            ..Transaction::default()
        };
        if !presets::valid_catalog_id(&id)
            || (active_name != CName::undefined() && name(active_name).is_empty())
        {
            return false;
        }
        tx.input = Some(Snapshot {
            id,
            active,
            active_name: name(active_name).into(),
            save_version: save.max(0) as u32,
            game_version: game.max(0) as u32,
            ..Snapshot::default()
        });
        Framework::env().info(format_args!(
            "preset_tx={id_number} phase=begin operation={operation:?}"
        ));
        true
    })
}

fn prepare(operation: Operation, backup_original: bool) -> bool {
    TX.with_borrow_mut(|tx| {
        if tx.invalid || tx.operation != operation {
            return false;
        }
        let Some(input) = &tx.input else {
            return false;
        };
        let prepared = match operation {
            Operation::Migration if !backup_original => presets::migrate(input),
            Operation::Migration => match (cache(), &tx.fingerprint) {
                (Some(cache), Some(key)) => {
                    backup::upsert_original(&cache, key, input).ok().flatten()
                }
                _ => {
                    Framework::env()
                        .warn("preset_source phase=backup reason=save_identity_unavailable");
                    None
                }
            },
            Operation::Uninstall => cache().and_then(|cache| {
                let converted = presets::uninstall(input)?;
                let directory = cache.join(&input.id);
                fs::create_dir_all(&directory).ok()?;
                let path = directory.join(format!("uninstall-{}.txex", new_id(tx.id)));
                (backup::write(&path, input, false)
                    || backup::read(&path).ok().flatten().as_ref() == Some(input))
                .then_some(converted)
            }),
            Operation::Recovery => None,
        };
        tx.verified = prepared.is_some() && (backup_original || operation == Operation::Uninstall);
        tx.result = prepared;
        Framework::env().info(format_args!(
            "preset_tx={} phase=prepare operation={operation:?} prepared={} backup_verified={}",
            tx.id,
            yes_no(tx.result.is_some()),
            yes_no(tx.verified),
        ));
        tx.result.is_some()
    })
}

fn recover(linked: CName) -> bool {
    if !cfg!(feature = "save-recovery") {
        return false;
    }
    TX.with_borrow_mut(|tx| {
        let (Some(key), Some(cache)) = (tx.fingerprint.clone(), cache()) else {
            return false;
        };
        let id = SEQUENCE.fetch_add(1, Relaxed) + 1;
        *tx = Transaction {
            id,
            operation: Operation::Recovery,
            started: Some(Instant::now()),
            fingerprint: Some(key.clone()),
            source: "lookup_failed",
            exact: "not_checked",
            linked: "not_checked",
            ..Transaction::default()
        };
        let lookup = (|| {
            if let Some(result) = backup::original(&cache, &key)? {
                tx.source = "exact";
                tx.exact = "verified";
                return Ok::<_, std::io::Error>(Some(result));
            }
            tx.exact = "missing_or_invalid";
            let linked = name(linked);
            if linked != key && backup::valid_fingerprint(linked) {
                if let Some(result) = backup::original(&cache, linked)? {
                    tx.source = "linked";
                    tx.linked = "verified";
                    return Ok(Some(result));
                }
                tx.linked = "missing_or_invalid";
            }
            Ok(None)
        })();
        match lookup {
            Err(error) => {
                tx.source = "backup_access_error";
                Framework::env().error(format_args!(
                    "preset_tx={id} phase=recovery reason=backup_access_error {error}"
                ));
                false
            }
            Ok(result) => {
                tx.verified = result.is_some();
                tx.result = Some(result.unwrap_or_else(|| {
                    tx.source = "factory";
                    Snapshot {
                        id: new_id(id),
                        outfits: vec![Outfit {
                            name: "TXEX.Nude".into(),
                            title: "Nude".into(),
                            owner: "TXEX".into(),
                            credential: intern("TransmogEX").into(),
                            aliases: vec!["TXEX.NUDE".into()],
                            ..Outfit::default()
                        }],
                        ..Snapshot::default()
                    }
                }));
                Framework::env().info(format_args!(
                    "preset_tx={id} phase=recovery fingerprint={key} source={}",
                    tx.source
                ));
                true
            }
        }
    })
}

fn fail_recovery(stage: CName, schema: i32, stock: i32, saved: i32) {
    let Some((id, report)) = TX.with_borrow(|tx| {
        let key = tx.fingerprint.as_deref()?;
        (tx.operation == Operation::Recovery).then(|| (tx.id, format!(
            "transaction={}\nfingerprint={key}\nschema={schema}\nstock={stock}\nsaved={saved}\nsource={}\nexact={}\nlinked={}\nstep={}\n",
            tx.id, tx.source, tx.exact, tx.linked, name(stage))))
    }) else { return; };
    Framework::env().error(format_args!("phase=recovery_fatal {report}"));
    if let Some(cache) = cache() {
        let _ = fs::create_dir_all(&cache);
        if let Ok(mut file) = fs::OpenOptions::new()
            .create_new(true)
            .write(true)
            .open(cache.join(format!("recovery-failure-{}.txt", new_id(id))))
        {
            let _ = file
                .write_all(report.as_bytes())
                .and_then(|_| file.sync_all());
        }
    }
    // Keep the existing fail-closed behavior when an enabled recovery could not
    // be committed. Continuing could allow game autosaves to replace good data.
    std::process::abort();
}

pub(crate) extern "C" fn register() {
    let item_type = if RttiSystem::get()
        .get_type(CName::new("gameItemID"))
        .is_some()
    {
        "gameItemID"
    } else {
        "ItemID"
    };
    macro_rules! snapshot {
        ($name:literal, $operation:expr) => {
            method!($name, Some("Bool"), bool, (
                input active: bool => "Bool", c"active"; input selected: CName => "CName", c"activeName";
                input id: CName => "CName", c"catalogId"; input save: i32 => "Int32", c"saveVersion";
                input game: i32 => "Int32", c"gameVersion";
            ), { begin($operation, active, selected, id, save, game) })
        };
    }
    let results = [
        snapshot!(c"TXEX_BeginMigration", Operation::Migration),
        snapshot!(c"TXEX_BeginUninstall", Operation::Uninstall),
        method!(c"TXEX_ValidateModId", Some("Bool"), bool, (input id: RedString => "String", c"id"), {
            presets::valid_owner(id.as_bytes())
        }),
        method!(c"TXEX_DeriveReservedPresetName", Some("CName"), CName, (
            input owner: CName => "CName", c"owner"; input title: CName => "CName", c"title";
        ), {
            if !presets::valid_owner(name(owner).as_bytes()) { return CName::undefined(); }
            presets::preset_name(name(title), name(owner)).map_or_else(CName::undefined, |text| intern(&text))
        }),
        method!(c"TXEX_CheckPresetPart", Some("Bool"), bool, (
            input item: Item => item_type, c"item"; input slot: TweakDbId => "TweakDBID", c"slot";
        ), { Part { item, slot: slot.into() }.valid() }),
        method!(c"TXEX_ReportPresetHandoff", None, (), (
            input count: i32 => "Int32", c"count"; input checked: i32 => "Int32", c"checked";
            input invalid: i32 => "Int32", c"invalid";
        ), { Framework::env().info(format_args!("Read-only Equipment-EX handoff: {count} outfits, {checked} parts, {invalid} invalid parts.")); }),
        method!(c"TXEX_AddMigrationOutfit", None, (), (
            input id: CName => "CName", c"name"; input title: CName => "CName", c"title";
            input owner: CName => "CName", c"owner"; input credential: CName => "CName", c"credential";
            input stamp: f32 => "Float", c"timestamp";
        ), { TX.with_borrow_mut(|tx| {
            if let Some(input) = &mut tx.input {
                tx.invalid |= name(id).is_empty() || (owner != CName::undefined() && name(owner).is_empty());
                input.outfits.push(Outfit {
                    name: name(id).into(), title: name(title).into(), owner: name(owner).into(),
                    credential: credential.into(), timestamp: stamp.to_bits(), ..Outfit::default()
                });
            }
        }); }),
        method!(c"TXEX_AddMigrationPart", None, (), (
            input active: bool => "Bool", c"active"; input item: Item => item_type, c"item";
            input slot: TweakDbId => "TweakDBID", c"slot";
        ), { TX.with_borrow_mut(|tx| {
            let Some(input) = &mut tx.input else { return; };
            let part = Part { item, slot: slot.into() };
            if !part.valid() { tx.invalid = true; return; }
            if active { input.active_parts.push(part); }
            else if let Some(outfit) = input.outfits.last_mut() { outfit.parts.push(part); }
            else { tx.invalid = true; }
        }); }),
        method!(c"TXEX_AddSnapshotAlias", None, (), (input alias: CName => "CName", c"alias"), {
            TX.with_borrow_mut(|tx| {
                if let Some(outfit) = tx.input.as_mut().and_then(|input| input.outfits.last_mut()) {
                    if name(alias).is_empty() { tx.invalid = true; } else { outfit.aliases.push(name(alias).into()); }
                }
            });
        }),
        method!(c"TXEX_PrepareMigration", Some("Bool"), bool, (input backup_original: bool => "Bool", c"backupOriginal"), {
            prepare(Operation::Migration, backup_original)
        }),
        method!(c"TXEX_PrepareUninstall", Some("Bool"), bool, (), {
            prepare(Operation::Uninstall, false)
        }),
        method!(
            c"TXEX_UninstallDeactivatesOutfit",
            Some("Bool"),
            bool,
            (),
            {
                TX.with_borrow(|tx| {
                    tx.operation == Operation::Uninstall
                        && tx.input.as_ref().is_some_and(|value| value.active)
                        && tx.result.as_ref().is_some_and(|value| !value.active)
                })
            }
        ),
        method!(c"TXEX_ReportSavedCatalog", None, (), (
            input count: i32 => "Int32", c"count"; input migrated: bool => "Bool", c"migrated";
            input initialized: bool => "Bool", c"initialized"; input id: CName => "CName", c"catalogId";
            input schema: i32 => "Int32", c"schema";
        ), {
            Framework::env().info(format_args!("session={} event=catalog_state saved_outfits={count} migrated={} initialized={} catalog_id={} schema={schema}", SESSION.load(Relaxed), yes_no(migrated), yes_no(initialized), name(id)));
        }),
        method!(c"TXEX_ReportCatalogSession", None, (), (
            input restored: bool => "Bool", c"restored"; input save: i32 => "Int32", c"saveVersion";
            input game: i32 => "Int32", c"gameVersion";
        ), {
            let session = SESSION.fetch_add(1, Relaxed) + 1;
            if restored { Framework::env().info(format_args!("session={session} event=session_ready source=save save_version={save} game_version={game}")); }
            else { Framework::env().info(format_args!("session={session} event=session_ready source=unreported")); }
        }),
        method!(c"TXEX_LogCatalogStep", None, (), (
            input event: CName => "CName", c"event"; input severity: i32 => "Int32", c"severity";
            input count: i32 => "Int32", c"input"; input output: i32 => "Int32", c"output";
        ), {
            let label = name(event);
            let line = format!("session={} event={label} input={count} output={output}", SESSION.load(Relaxed));
            match severity { 2 => Framework::env().error(line), 1 => Framework::env().warn(line), _ => Framework::env().info(line) }
        }),
        method!(c"TXEX_MigrationName", Some("CName"), CName, (input index: i32 => "Int32", c"index"), {
            TX.with_borrow(|tx| tx.result.as_ref().map_or_else(CName::undefined, |result| {
                if index == -1 { intern(&result.active_name) }
                else { result.outfits.get(index as usize).map_or_else(CName::undefined, |outfit| intern(&outfit.name)) }
            }))
        }),
        method!(c"TXEX_PreparedCatalogId", Some("CName"), CName, (), {
            TX.with_borrow(|tx| {
                tx.result
                    .as_ref()
                    .map_or_else(CName::undefined, |value| intern(&value.id))
            })
        }),
        method!(c"TXEX_PreparedSourceKey", Some("CName"), CName, (), {
            TX.with_borrow(|tx| {
                tx.result
                    .as_ref()
                    .map_or_else(CName::undefined, |value| intern(&value.source_key))
            })
        }),
        method!(c"TXEX_SetPresetSession", None, (), (
            input ready: bool => "Bool", c"ready"; input restored: bool => "Bool", c"restored";
        ), {
            let fingerprint = save_source::session(ready, restored);
            if ready && restored && fingerprint.is_none() {
                Framework::env().info("preset_source phase=recovery_gate result=save_identity_unavailable");
            }
            TX.with_borrow_mut(|tx| *tx = Transaction { fingerprint, ..Transaction::default() });
        }),
        method!(c"TXEX_HasPresetSource", Some("Bool"), bool, (), {
            TX.with_borrow(|tx| tx.fingerprint.is_some())
        }),
        method!(c"TXEX_IsPresetRecoveryEnabled", Some("Bool"), bool, (), {
            cfg!(feature = "save-recovery")
        }),
        method!(c"TXEX_ClassifyPresetLoad", Some("Int32"), i32, (
            input stock: i32 => "Int32", c"stock"; input saved: i32 => "Int32", c"saved"; input matches: bool => "Bool", c"matches";
        ), { presets::classify(stock, saved, matches) }),
        method!(c"TXEX_PrepareRecovery", Some("Bool"), bool, (input linked: CName => "CName", c"linked"), { recover(linked) }),
        method!(c"TXEX_ReadRecoveredOutfit", Some("Bool"), bool, (
            input index: i32 => "Int32", c"index"; out id: CName => "CName", c"name"; out title: CName => "CName", c"title";
            out owner: CName => "CName", c"owner"; out credential: CName => "CName", c"credential"; out alias: CName => "CName", c"alias";
            out stamp: f32 => "Float", c"timestamp"; out count: i32 => "Int32", c"count";
        ), { TX.with_borrow(|tx| {
            let Some(outfit) = tx.result.as_ref().and_then(|result| result.outfits.get(index as usize)) else { return false; };
            if id.is_null() || title.is_null() || owner.is_null() || credential.is_null()
                || alias.is_null() || stamp.is_null() || count.is_null() { return false; }
            unsafe {
                id.write(intern(&outfit.name)); title.write(intern(&outfit.title)); owner.write(intern(&outfit.owner));
                credential.write(outfit.credential.into()); alias.write(outfit.aliases.first().map_or_else(CName::undefined, |a| intern(a)));
                stamp.write(f32::from_bits(outfit.timestamp)); count.write(outfit.parts.len() as i32);
            }
            true
        }) }),
        method!(c"TXEX_ReadRecoveredPart", Some("Bool"), bool, (
            input index: i32 => "Int32", c"index"; input part_index: i32 => "Int32", c"partIndex";
            out item: Item => item_type, c"item"; out slot: TweakDbId => "TweakDBID", c"slot";
        ), { TX.with_borrow(|tx| {
            let Some(part) = tx.result.as_ref().and_then(|value| value.outfits.get(index as usize))
                .and_then(|outfit| outfit.parts.get(part_index as usize)) else { return false; };
            if item.is_null() || slot.is_null() { return false; }
            unsafe { item.write(part.item.clone()); slot.write(part.slot.into()); }
            part.valid()
        }) }),
        method!(c"TXEX_FailPresetRecovery", None, (), (
            input stage: CName => "CName", c"stage"; input schema: i32 => "Int32", c"schema";
            input stock: i32 => "Int32", c"stock"; input saved: i32 => "Int32", c"saved";
        ), { fail_recovery(stage, schema, stock, saved); }),
        method!(c"TXEX_EndMigration", None, (), (input committed: bool => "Bool", c"committed"), {
            TX.with_borrow_mut(|tx| {
                let elapsed = tx.started.map_or(0, |start| start.elapsed().as_millis());
                Framework::env().info(format_args!("preset_tx={} phase=end operation={:?} committed={} backup_verified={} elapsed_ms={elapsed}", tx.id, tx.operation, yes_no(committed), yes_no(tx.verified)));
                tx.input = None;
                tx.result = None;
            });
        }),
    ];
    if results.contains(&false) {
        Framework::env().error("Could not register all wardrobe bindings.");
    }
}
