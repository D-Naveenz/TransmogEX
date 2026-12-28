//! Read and publish the legacy TXEXPRE binary format. Version 3 appends a
//! lowercase SHA-256 checksum, and versions 1 and 2 remain readable.

use std::{
    ffi::c_void,
    fs::{self, File, OpenOptions},
    io::{self, Read, Write},
    os::windows::ffi::OsStrExt,
    path::Path,
    ptr::{null, null_mut},
    sync::atomic::{AtomicU64, Ordering},
};

use crate::presets::{Item, Outfit, Part, Snapshot, migrate, valid_catalog_id};

#[cfg(any(test, feature = "save-stream-probe"))]
use std::os::windows::fs::OpenOptionsExt;

const MAGIC: &[u8] = b"TXEXPRE";
const MAX_FILE: usize = 16 * 1024 * 1024;
const MAX_TEXT: usize = 4096;
const MAX_ENTRIES: usize = 100_000;

type Handle = *mut c_void;

#[link(name = "bcrypt")]
unsafe extern "system" {
    fn BCryptOpenAlgorithmProvider(
        algorithm: *mut Handle,
        name: *const u16,
        implementation: *const u16,
        flags: u32,
    ) -> i32;
    fn BCryptCreateHash(
        algorithm: Handle,
        hash: *mut Handle,
        object: *mut u8,
        object_len: u32,
        secret: *mut u8,
        secret_len: u32,
        flags: u32,
    ) -> i32;
    fn BCryptHashData(hash: Handle, bytes: *const u8, length: u32, flags: u32) -> i32;
    fn BCryptFinishHash(hash: Handle, output: *mut u8, length: u32, flags: u32) -> i32;
    fn BCryptDestroyHash(hash: Handle) -> i32;
    fn BCryptCloseAlgorithmProvider(algorithm: Handle, flags: u32) -> i32;
}

#[link(name = "kernel32")]
unsafe extern "system" {
    fn MoveFileExW(source: *const u16, destination: *const u16, flags: u32) -> i32;
}

struct Digest {
    algorithm: Handle,
    hash: Handle,
}

impl Digest {
    fn new() -> Option<Self> {
        let mut state = Self {
            algorithm: null_mut(),
            hash: null_mut(),
        };
        let name = [83, 72, 65, 50, 53, 54, 0]; // BCRYPT_SHA256_ALGORITHM
        // Windows allocates the hash object when the backing buffer is null.
        unsafe {
            if BCryptOpenAlgorithmProvider(&mut state.algorithm, name.as_ptr(), null(), 0) < 0
                || BCryptCreateHash(
                    state.algorithm,
                    &mut state.hash,
                    null_mut(),
                    0,
                    null_mut(),
                    0,
                    0,
                ) < 0
            {
                return None;
            }
        }
        Some(state)
    }

    fn add(&self, bytes: &[u8]) -> Option<()> {
        let length = u32::try_from(bytes.len()).ok()?;
        (unsafe { BCryptHashData(self.hash, bytes.as_ptr(), length, 0) } >= 0).then_some(())
    }

    fn finish(self) -> Option<String> {
        let mut bytes = [0u8; 32];
        if unsafe { BCryptFinishHash(self.hash, bytes.as_mut_ptr(), 32, 0) } < 0 {
            return None;
        }
        Some(bytes.iter().map(|byte| format!("{byte:02x}")).collect())
    }
}

impl Drop for Digest {
    fn drop(&mut self) {
        unsafe {
            if !self.hash.is_null() {
                BCryptDestroyHash(self.hash);
            }
            if !self.algorithm.is_null() {
                BCryptCloseAlgorithmProvider(self.algorithm, 0);
            }
        }
    }
}

fn hash(bytes: &[u8]) -> Option<String> {
    let digest = Digest::new()?;
    digest.add(bytes)?;
    digest.finish()
}

#[cfg(feature = "save-stream-probe")]
pub(crate) fn fingerprint(path: &Path) -> Option<String> {
    // FILE_SHARE_READ prevents computing a fingerprint while the save is writable.
    let mut file = OpenOptions::new()
        .read(true)
        .share_mode(1)
        .custom_flags(0x0800_0000)
        .open(path)
        .ok()?;
    let digest = Digest::new()?;
    let mut buffer = [0; 64 * 1024];
    let mut read = file.read(&mut buffer).ok()?;
    if read == 0 {
        return None;
    }
    while read != 0 {
        digest.add(&buffer[..read])?;
        read = file.read(&mut buffer).ok()?;
    }
    digest.finish()
}

#[derive(Default)]
struct Writer(Vec<u8>);

impl Writer {
    fn count(&mut self, value: usize, limit: usize) -> Option<()> {
        if value > limit {
            return None;
        }
        self.0.extend((value as u32).to_le_bytes());
        Some(())
    }

    fn text(&mut self, text: &str) -> Option<()> {
        self.count(text.len(), MAX_TEXT)?;
        self.0.extend(text.as_bytes());
        Some(())
    }

    fn items(&mut self, parts: &[Part]) -> Option<()> {
        self.count(parts.len(), MAX_ENTRIES)?;
        for part in parts {
            self.0.extend(part.item.record.to_le_bytes());
            self.0.extend(part.item.seed.to_le_bytes());
            self.0.extend(part.item.counter.to_le_bytes());
            self.0.extend([part.item.structure, part.item.flags]);
            self.0.extend(part.slot.to_le_bytes());
        }
        Some(())
    }
}

fn encode(snapshot: &Snapshot) -> Option<Vec<u8>> {
    let mut writer = Writer(b"TXEXPRE\x03".to_vec());
    writer.text(&snapshot.id)?;
    writer.0.extend(snapshot.save_version.to_le_bytes());
    writer.0.extend(snapshot.game_version.to_le_bytes());
    writer.text(&snapshot.source_key)?;
    writer.0.push(snapshot.active as u8);
    writer.text(&snapshot.active_name)?;
    writer.items(&snapshot.active_parts)?;
    writer.count(snapshot.outfits.len(), MAX_ENTRIES)?;
    for outfit in &snapshot.outfits {
        writer.text(&outfit.name)?;
        writer.text(&outfit.title)?;
        writer.text(&outfit.owner)?;
        writer.0.extend(outfit.credential.to_le_bytes());
        writer.0.extend(outfit.timestamp.to_le_bytes());
        writer.count(outfit.aliases.len(), MAX_ENTRIES)?;
        for alias in &outfit.aliases {
            writer.text(alias)?;
            if writer.0.len() > MAX_FILE {
                return None;
            }
        }
        writer.items(&outfit.parts)?;
        if writer.0.len() > MAX_FILE {
            return None;
        }
    }
    if writer.0.len() > MAX_FILE - 64 {
        return None;
    }
    writer.0.extend(hash(&writer.0)?.as_bytes());
    Some(writer.0)
}

struct Reader<'a>(&'a [u8]);

impl Reader<'_> {
    fn number<const N: usize>(&mut self) -> Option<[u8; N]> {
        let (bytes, tail) = self.0.split_at_checked(N)?;
        self.0 = tail;
        bytes.try_into().ok()
    }

    fn count(&mut self, maximum: usize) -> Option<usize> {
        let count = u32::from_le_bytes(self.number()?) as usize;
        (count <= maximum).then_some(count)
    }

    fn text(&mut self) -> Option<String> {
        let count = self.count(MAX_TEXT)?;
        let (bytes, tail) = self.0.split_at_checked(count)?;
        self.0 = tail;
        String::from_utf8(bytes.to_vec()).ok()
    }

    fn items(&mut self) -> Option<Vec<Part>> {
        let count = self.count(MAX_ENTRIES)?;
        if self.0.len() < count * 24 {
            return None;
        }
        (0..count)
            .map(|_| {
                Some(Part {
                    item: Item {
                        record: u64::from_le_bytes(self.number()?),
                        seed: u32::from_le_bytes(self.number()?),
                        counter: u16::from_le_bytes(self.number()?),
                        structure: self.number::<1>()?[0],
                        flags: self.number::<1>()?[0],
                    },
                    slot: u64::from_le_bytes(self.number()?),
                })
            })
            .collect()
    }
}

fn decode(mut contents: &[u8]) -> Option<Snapshot> {
    let &version = contents.strip_prefix(MAGIC)?.first()?;
    if version == 3 {
        let (body, digest) = contents.split_at_checked(contents.len().checked_sub(64)?)?;
        if hash(body)?.as_bytes() != digest {
            return None;
        }
        contents = body;
    } else if !matches!(version, 1 | 2) {
        return None;
    }
    let mut reader = Reader(contents.get(8..)?);
    let mut snapshot = Snapshot::default();
    if version >= 2 {
        snapshot.id = reader.text()?;
        snapshot.save_version = u32::from_le_bytes(reader.number()?);
        snapshot.game_version = u32::from_le_bytes(reader.number()?);
        if version == 3 {
            snapshot.source_key = reader.text()?;
        }
    }
    snapshot.active = match reader.number::<1>()?[0] {
        0 => false,
        1 => true,
        _ => return None,
    };
    snapshot.active_name = reader.text()?;
    snapshot.active_parts = reader.items()?;
    for _ in 0..reader.count(MAX_ENTRIES)? {
        let name = reader.text()?;
        let title = reader.text()?;
        let owner = reader.text()?;
        let credential = u64::from_le_bytes(reader.number()?);
        let timestamp = u32::from_le_bytes(reader.number()?);
        let aliases = (0..reader.count(MAX_ENTRIES)?)
            .map(|_| reader.text())
            .collect::<Option<_>>()?;
        let parts = reader.items()?;
        snapshot.outfits.push(Outfit {
            name,
            title,
            owner,
            credential,
            timestamp,
            aliases,
            parts,
        });
    }
    reader.0.is_empty().then_some(snapshot)
}

pub(crate) fn read(path: &Path) -> io::Result<Option<Snapshot>> {
    let metadata = match fs::metadata(path) {
        Ok(metadata) => metadata,
        Err(error)
            if matches!(
                error.kind(),
                io::ErrorKind::NotFound | io::ErrorKind::NotADirectory
            ) =>
        {
            return Ok(None);
        }
        Err(error) => return Err(error),
    };
    if !metadata.is_file() || metadata.len() > MAX_FILE as u64 {
        return Ok(None);
    }
    let mut contents = Vec::new();
    File::open(path)?
        .take((MAX_FILE + 1) as u64)
        .read_to_end(&mut contents)?;
    Ok((contents.len() as u64 == metadata.len())
        .then(|| decode(&contents))
        .flatten())
}

/// Durably write a unique temporary file, verify its decoded content, then
/// atomically publish it. Replacement is reserved for save-keyed originals.
pub(crate) fn write(path: &Path, snapshot: &Snapshot, replace: bool) -> bool {
    static SEQUENCE: AtomicU64 = AtomicU64::new(0);
    let Some(bytes) = encode(snapshot) else {
        return false;
    };
    let mut pending = path.as_os_str().to_os_string();
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    pending.push(format!(
        ".{}.{stamp}.{}.tmp",
        std::process::id(),
        SEQUENCE.fetch_add(1, Ordering::Relaxed)
    ));
    let pending = Path::new(&pending);
    let Ok(mut file) = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(pending)
    else {
        return false;
    };
    let written = file.write_all(&bytes).and_then(|_| file.sync_all()).is_ok();
    drop(file);
    if written && read(pending).ok().flatten().as_ref() == Some(snapshot) {
        let wide = |path: &Path| {
            path.as_os_str()
                .encode_wide()
                .chain([0])
                .collect::<Vec<_>>()
        };
        let flags = 8 | u32::from(replace); // MOVEFILE_WRITE_THROUGH | MOVEFILE_REPLACE_EXISTING
        if unsafe { MoveFileExW(wide(pending).as_ptr(), wide(path).as_ptr(), flags) } != 0 {
            return true;
        }
    }
    let _ = fs::remove_file(pending);
    false
}

pub(crate) fn valid_fingerprint(text: &str) -> bool {
    text.len() == 64
        && text
            .bytes()
            .all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
}

fn valid_original(snapshot: &Snapshot) -> bool {
    valid_catalog_id(&snapshot.id)
        && !snapshot.outfits.is_empty()
        && snapshot
            .active_parts
            .iter()
            .chain(snapshot.outfits.iter().flat_map(|outfit| &outfit.parts))
            .all(Part::valid)
}

pub(crate) fn original(cache: &Path, key: &str) -> io::Result<Option<Snapshot>> {
    if !valid_fingerprint(key) {
        return Ok(None);
    }
    Ok(read(&cache.join("originals").join(format!("{key}.txex")))?
        .filter(|snapshot| snapshot.source_key == key && valid_original(snapshot))
        .and_then(|snapshot| migrate(&snapshot)))
}

pub(crate) fn upsert_original(
    cache: &Path,
    key: &str,
    snapshot: &Snapshot,
) -> io::Result<Option<Snapshot>> {
    if !valid_fingerprint(key) || !valid_original(snapshot) {
        return Ok(None);
    }
    let directory = cache.join("originals");
    fs::create_dir_all(&directory)?;
    let path = directory.join(format!("{key}.txex"));
    let mut snapshot = snapshot.clone();
    snapshot.source_key = key.into();
    let previous = read(&path)?;
    if let Some(existing) = previous
        .as_ref()
        .filter(|existing| existing.source_key == key && valid_original(existing))
    {
        snapshot.id.clone_from(&existing.id);
    }
    let converted = migrate(&snapshot);
    if converted.is_none()
        || (previous.as_ref() != Some(&snapshot) && !write(&path, &snapshot, true))
    {
        return Ok(None);
    }
    Ok(converted)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample() -> Snapshot {
        let part = Part {
            item: Item {
                record: 0x0123456789abcdef,
                seed: 0xf1e2d3c4,
                counter: 0xa8b9,
                structure: 6,
                flags: 7,
            },
            slot: 0x0102030405060708,
        };
        Snapshot {
            id: "TXEX-100-200-1".into(),
            save_version: 277,
            game_version: 2510,
            active: true,
            active_name: "TXEX.Nude".into(),
            active_parts: vec![part.clone()],
            outfits: vec![Outfit {
                name: "TXEX.Nude".into(),
                title: "Nude".into(),
                owner: "TXEX".into(),
                credential: 5,
                aliases: vec!["TXEX.NUDE".into()],
                parts: vec![part],
                timestamp: 0x42080000,
            }],
            source_key: String::new(),
        }
    }

    #[test]
    fn matches_the_cpp_writers_bytes_and_reads_all_versions() {
        let snapshot = sample();
        let bytes = encode(&snapshot).unwrap();
        // Produced independently by the old C++ writer with the same fields.
        assert_eq!(
            hash(&bytes).as_deref(),
            Some("1c0050a00bcf4bc5b68ade40ff76afe81b27095ff11064496baf8a846119c873")
        );
        assert_eq!(decode(&bytes), Some(snapshot.clone()));
        let catalog_end = 8 + 12 + snapshot.id.len();
        let fields = &bytes[catalog_end + 4..bytes.len() - 64];
        let v2 = [b"TXEXPRE\x02".as_slice(), &bytes[8..catalog_end], fields].concat();
        assert_eq!(decode(&v2), Some(snapshot.clone()));
        let v1 = [b"TXEXPRE\x01".as_slice(), fields].concat();
        assert_eq!(
            decode(&v1),
            Some(Snapshot {
                id: String::new(),
                save_version: 0,
                game_version: 0,
                ..snapshot
            })
        );
        assert!(decode(&bytes[..bytes.len() - 1]).is_none());
        let mut corrupt = bytes;
        corrupt[10] ^= 1;
        assert!(decode(&corrupt).is_none());
    }

    #[test]
    fn failed_or_locked_replacement_preserves_the_verified_backup() {
        let directory = std::env::temp_dir().join(format!("txex-backup-{}", std::process::id()));
        fs::create_dir(&directory).unwrap();
        let key = "a".repeat(64);
        let before = sample();
        let first = upsert_original(&directory, &key, &before).unwrap().unwrap();
        assert_eq!(
            upsert_original(&directory, &key, &before).unwrap(),
            Some(first.clone())
        );
        let path = directory.join("originals").join(format!("{key}.txex"));
        let lock = OpenOptions::new()
            .read(true)
            .share_mode(1)
            .open(&path)
            .unwrap();
        let mut updated = before.clone();
        updated.id = "TXEX-1-2-3".into();
        updated.outfits[0].title = "Changed".into();
        assert!(
            upsert_original(&directory, &key, &updated)
                .unwrap()
                .is_none()
        );
        drop(lock);
        assert_eq!(original(&directory, &key).unwrap(), Some(first.clone()));
        let converted = upsert_original(&directory, &key, &updated)
            .unwrap()
            .unwrap();
        assert_eq!(converted.id, first.id);
        assert_eq!(converted.outfits[0].name, "TXEX.Changed");
        let wrong_key = "b".repeat(64);
        let wrong_path = directory
            .join("originals")
            .join(format!("{wrong_key}.txex"));
        fs::copy(&path, &wrong_path).unwrap();
        assert!(original(&directory, &wrong_key).unwrap().is_none());
        assert!(original(&directory, "../outfits").unwrap().is_none());
        fs::remove_file(wrong_path).unwrap();
        fs::remove_file(path).unwrap();
        fs::remove_dir(directory.join("originals")).unwrap();
        fs::remove_dir(directory).unwrap();
    }
}
