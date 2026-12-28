//! The encrypted vault file.
//!
//! One JSON file, readable as text, holding:
//! - a random 256-bit data key (DEK) wrapped twice:
//!   - **personal slot**: key = HMAC-SHA256(Argon2id(personal password),
//!     device secret). Daily unlock; only works on the device it was set on.
//!   - **master slot**: key = Argon2id(master key). Recovery: works
//!     anywhere, and re-binds the personal slot to the new device.
//! - the entries and settings, sealed with the DEK (XChaCha20-Poly1305).
//!
//! The device secret is derived from `/etc/machine-id` and never stored;
//! the header keeps a short tag of it so "wrong password" and "different
//! device" can be told apart.
//!
//! This keeps LupusGuard's model (two keys, device lock) with modern
//! parts: Argon2id instead of PBKDF2, a real CSPRNG for the master key,
//! the machine id instead of a hostname/RAM-size fingerprint (which broke
//! on a RAM upgrade), a failure counter that survives restarts, and atomic
//! 0600 writes.

use crate::entry::Entry;
use chacha20poly1305::aead::{Aead, Payload};
use chacha20poly1305::{KeyInit, XChaCha20Poly1305, XNonce};
use data_encoding::{BASE64, HEXLOWER};
use hmac::{Hmac, Mac};
use serde::{Deserialize, Serialize};
use sha2::Sha256;
use std::fmt;
use std::io::Write;
use std::path::{Path, PathBuf};
use zeroize::{Zeroize, Zeroizing};

const FORMAT: &str = "furarchy-mfa";
const VERSION: u32 = 1;
const AAD_PERSONAL: &[u8] = b"furarchy-mfa v1 personal slot";
const AAD_MASTER: &[u8] = b"furarchy-mfa v1 master slot";
const AAD_DATA: &[u8] = b"furarchy-mfa v1 data";

#[derive(Debug)]
pub enum Error {
    Io(std::io::Error),
    /// Not a vault, or damaged. The text says what.
    Format(String),
    WrongPassword,
    WrongMaster,
    /// The personal slot belongs to another device: the master key is
    /// needed once to move it here.
    DeviceChanged,
    /// Too many wrong passwords: the vault was wiped.
    Wiped,
    Crypto(String),
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Io(error) => write!(f, "{error}"),
            Self::Format(what) => write!(f, "not a FurArchy MFA vault: {what}"),
            Self::WrongPassword => write!(f, "wrong personal password"),
            Self::WrongMaster => write!(f, "wrong master key"),
            Self::DeviceChanged => write!(f, "this vault was set up on another device; the master key is needed once"),
            Self::Wiped => write!(f, "too many wrong passwords: the vault was wiped"),
            Self::Crypto(what) => write!(f, "encryption error: {what}"),
        }
    }
}

impl std::error::Error for Error {}

impl From<std::io::Error> for Error {
    fn from(error: std::io::Error) -> Self {
        Self::Io(error)
    }
}

pub type Result<T> = std::result::Result<T, Error>;

/// Argon2id cost. The default (64 MiB, 3 passes) takes ~0.2 s here.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct KdfParams {
    pub memory_kib: u32,
    pub iterations: u32,
    pub parallelism: u32,
}

impl Default for KdfParams {
    fn default() -> Self {
        Self { memory_kib: 64 * 1024, iterations: 3, parallelism: 1 }
    }
}

impl KdfParams {
    /// For tests only: fast and weak.
    pub fn insecure_fast() -> Self {
        Self { memory_kib: 8, iterations: 1, parallelism: 1 }
    }

    fn derive(&self, password: &[u8], salt: &[u8]) -> Result<Zeroizing<[u8; 32]>> {
        let params = argon2::Params::new(self.memory_kib, self.iterations, self.parallelism, Some(32))
            .map_err(|e| Error::Format(format!("bad KDF parameters: {e}")))?;
        let argon = argon2::Argon2::new(argon2::Algorithm::Argon2id, argon2::Version::V0x13, params);
        let mut out = Zeroizing::new([0u8; 32]);
        argon
            .hash_password_into(password, salt, out.as_mut())
            .map_err(|e| Error::Crypto(e.to_string()))?;
        Ok(out)
    }
}

/// What ties the personal slot to this machine.
#[derive(Clone)]
pub struct Device {
    secret: Zeroizing<[u8; 32]>,
}

impl Device {
    /// This machine, from `/etc/machine-id` (systemd), app-specific so the
    /// raw id never ends up in a key.
    pub fn current() -> Result<Self> {
        let id = std::fs::read_to_string("/etc/machine-id")
            .or_else(|_| std::fs::read_to_string("/var/lib/dbus/machine-id"))?;
        Ok(Self::from_id(id.trim()))
    }

    pub fn from_id(id: &str) -> Self {
        let mut mac = <Hmac<Sha256> as KeyInit>::new_from_slice(id.as_bytes()).expect("any key length");
        mac.update(b"org.furarchy.Mfa device v1");
        let mut secret = Zeroizing::new([0u8; 32]);
        secret.copy_from_slice(&mac.finalize().into_bytes());
        Self { secret }
    }

    fn tag(&self) -> String {
        let mut mac = <Hmac<Sha256> as KeyInit>::new_from_slice(self.secret.as_ref()).expect("any key length");
        mac.update(b"tag");
        HEXLOWER.encode(&mac.finalize().into_bytes()[..8])
    }
}

/// Settings stored encrypted with the entries.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct Settings {
    pub auto_lock: bool,
    pub lock_minutes: u32,
    /// Clear a copied code from the clipboard after this many seconds
    /// (0 = never).
    pub clipboard_seconds: u32,
}

impl Default for Settings {
    fn default() -> Self {
        Self { auto_lock: true, lock_minutes: 5, clipboard_seconds: 30 }
    }
}

#[derive(Debug, Default, Clone, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct Data {
    pub entries: Vec<Entry>,
    pub settings: Settings,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct Slot {
    salt: String,
    nonce: String,
    key: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct Sealed {
    nonce: String,
    ciphertext: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct VaultFile {
    format: String,
    version: u32,
    kdf: KdfParams,
    device_tag: String,
    /// Wipe after this many wrong passwords in a row (0 = never). Outside
    /// the encryption so it works while locked.
    #[serde(default)]
    wipe_after: u32,
    /// Wrong passwords in a row, across restarts.
    #[serde(default)]
    failures: u32,
    personal: Slot,
    master: Slot,
    data: Sealed,
}

/// An unlocked vault. The data key and secrets are zeroed on drop.
pub struct Vault {
    path: PathBuf,
    file: VaultFile,
    dek: Zeroizing<[u8; 32]>,
    pub data: Data,
}

impl Drop for Vault {
    fn drop(&mut self) {
        // Entries zeroize themselves; settings hold nothing secret.
        self.data.entries.clear();
    }
}

fn random<const N: usize>() -> Result<[u8; N]> {
    let mut bytes = [0u8; N];
    getrandom::fill(&mut bytes).map_err(|e| Error::Crypto(e.to_string()))?;
    Ok(bytes)
}

fn b64(text: &str, what: &str) -> Result<Vec<u8>> {
    BASE64.decode(text.as_bytes()).map_err(|_| Error::Format(format!("{what} is not base64")))
}

fn seal(key: &[u8; 32], plain: &[u8], aad: &[u8]) -> Result<(String, String)> {
    let nonce = random::<24>()?;
    let cipher = XChaCha20Poly1305::new_from_slice(key).map_err(|e| Error::Crypto(e.to_string()))?;
    let sealed = cipher
        .encrypt(&XNonce::from(nonce), Payload { msg: plain, aad })
        .map_err(|e| Error::Crypto(e.to_string()))?;
    Ok((BASE64.encode(&nonce), BASE64.encode(&sealed)))
}

/// `None` when the key is wrong (or the data was tampered with).
fn open(key: &[u8; 32], nonce: &str, sealed: &str, aad: &[u8]) -> Result<Option<Zeroizing<Vec<u8>>>> {
    let nonce = b64(nonce, "nonce")?;
    let nonce = XNonce::try_from(nonce.as_slice()).map_err(|_| Error::Format("nonce length".into()))?;
    let sealed = b64(sealed, "ciphertext")?;
    let cipher = XChaCha20Poly1305::new_from_slice(key).map_err(|e| Error::Crypto(e.to_string()))?;
    Ok(cipher.decrypt(&nonce, Payload { msg: &sealed, aad }).ok().map(Zeroizing::new))
}

fn personal_kek(kdf: &KdfParams, password: &str, salt: &[u8], device: &Device) -> Result<Zeroizing<[u8; 32]>> {
    let stretched = kdf.derive(password.as_bytes(), salt)?;
    let mut mac = <Hmac<Sha256> as KeyInit>::new_from_slice(stretched.as_ref()).expect("any key length");
    mac.update(device.secret.as_ref());
    let mut kek = Zeroizing::new([0u8; 32]);
    kek.copy_from_slice(&mac.finalize().into_bytes());
    Ok(kek)
}

fn make_slot(kek: &[u8; 32], salt: [u8; 16], dek: &[u8; 32], aad: &[u8]) -> Result<Slot> {
    let (nonce, key) = seal(kek, dek, aad)?;
    Ok(Slot { salt: BASE64.encode(&salt), nonce, key })
}

fn open_slot(kek: &[u8; 32], slot: &Slot, aad: &[u8]) -> Result<Option<Zeroizing<[u8; 32]>>> {
    let Some(plain) = open(kek, &slot.nonce, &slot.key, aad)? else {
        return Ok(None);
    };
    let dek: [u8; 32] = plain.as_slice().try_into().map_err(|_| Error::Format("data key length".into()))?;
    Ok(Some(Zeroizing::new(dek)))
}

fn read_file(path: &Path) -> Result<VaultFile> {
    let text = std::fs::read_to_string(path)?;
    parse_file(&text)
}

fn parse_file(text: &str) -> Result<VaultFile> {
    let file: VaultFile = serde_json::from_str(text).map_err(|e| Error::Format(e.to_string()))?;
    if file.format != FORMAT {
        return Err(Error::Format(format!("format is {:?}", file.format)));
    }
    if file.version != VERSION {
        return Err(Error::Format(format!("version {} is newer than this app", file.version)));
    }
    Ok(file)
}

/// Write `text` to `path` atomically, readable by the owner only.
/// Whole file or nothing, readable by the user only.
pub fn write_private(path: &Path, text: &[u8]) -> Result<()> {
    use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
    let dir = path.parent().filter(|d| !d.as_os_str().is_empty()).unwrap_or(Path::new("."));
    std::fs::DirBuilder::new().recursive(true).mode(0o700).create(dir)?;
    let tmp = dir.join(format!(
        ".{}.tmp",
        path.file_name().map(|n| n.to_string_lossy()).unwrap_or_default()
    ));
    {
        let mut file = std::fs::OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(true)
            .mode(0o600)
            .open(&tmp)?;
        file.write_all(text)?;
        file.sync_all()?;
    }
    std::fs::rename(&tmp, path)?;
    Ok(())
}

/// Make a master key to write down: 32 characters from an alphabet without
/// look-alikes (no 0/O, 1/I/L), in groups of four. ~160 bits.
pub fn generate_master_key() -> Result<String> {
    const ALPHABET: &[u8] = b"ABCDEFGHJKMNPQRSTUVWXYZ23456789";
    let mut key = String::new();
    while key.chars().filter(|c| *c != '-').count() < 32 {
        for byte in random::<64>()? {
            // Rejection sampling keeps it uniform: 248 = 8 * 31.
            if byte < 248 && key.chars().filter(|c| *c != '-').count() < 32 {
                let count = key.chars().filter(|c| *c != '-').count();
                if count > 0 && count % 4 == 0 {
                    key.push('-');
                }
                key.push(ALPHABET[(byte % 31) as usize] as char);
            }
        }
    }
    Ok(key)
}

/// How the master key is compared: generated keys may be typed without
/// dashes or in lower case.
fn canonical_master(master: &str) -> String {
    let trimmed = master.trim();
    let looks_generated = trimmed.len() >= 32
        && trimmed.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == ' ');
    if looks_generated {
        trimmed
            .chars()
            .filter(|c| c.is_ascii_alphanumeric())
            .map(|c| c.to_ascii_uppercase())
            .collect()
    } else {
        master.to_string()
    }
}

/// Overwrite with random bytes, sync, remove. On copy-on-write file
/// systems (btrfs) and SSDs the old blocks may survive; they hold only
/// ciphertext, and the keys to it were in the same file.
pub fn wipe(path: &Path) -> Result<()> {
    if let Ok(meta) = std::fs::metadata(path) {
        let mut file = std::fs::OpenOptions::new().write(true).open(path)?;
        let mut left = meta.len() as usize;
        while left > 0 {
            let chunk = random::<256>()?;
            let n = left.min(chunk.len());
            file.write_all(&chunk[..n])?;
            left -= n;
        }
        file.sync_all()?;
        std::fs::remove_file(path)?;
    }
    Ok(())
}

/// What is known about a vault before unlocking it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Info {
    pub this_device: bool,
    pub wipe_after: u32,
    pub failures: u32,
}

pub fn info(path: &Path, device: &Device) -> Result<Info> {
    let file = read_file(path)?;
    Ok(Info { this_device: file.device_tag == device.tag(), wipe_after: file.wipe_after, failures: file.failures })
}

impl Vault {
    pub fn exists(path: &Path) -> bool {
        path.is_file()
    }

    /// A new, empty vault. Refuses to replace an existing file.
    pub fn create(path: &Path, master: &str, personal: &str, device: &Device, kdf: KdfParams) -> Result<Self> {
        if path.exists() {
            return Err(Error::Io(std::io::Error::new(
                std::io::ErrorKind::AlreadyExists,
                format!("{} already exists", path.display()),
            )));
        }
        if master.trim().is_empty() || personal.is_empty() {
            return Err(Error::Format("passwords can't be empty".into()));
        }
        let dek = Zeroizing::new(random::<32>()?);
        let personal_salt = random::<16>()?;
        let master_salt = random::<16>()?;
        let p_kek = personal_kek(&kdf, personal, &personal_salt, device)?;
        let m_kek = kdf.derive(canonical_master(master).as_bytes(), &master_salt)?;
        let file = VaultFile {
            format: FORMAT.into(),
            version: VERSION,
            kdf,
            device_tag: device.tag(),
            wipe_after: 0,
            failures: 0,
            personal: make_slot(&p_kek, personal_salt, &dek, AAD_PERSONAL)?,
            master: make_slot(&m_kek, master_salt, &dek, AAD_MASTER)?,
            data: Sealed { nonce: String::new(), ciphertext: String::new() },
        };
        let mut vault = Self { path: path.to_path_buf(), file, dek, data: Data::default() };
        vault.save()?;
        Ok(vault)
    }

    /// Daily unlock with the personal password on this device.
    pub fn unlock(path: &Path, personal: &str, device: &Device) -> Result<Self> {
        let mut file = read_file(path)?;
        if file.device_tag != device.tag() {
            return Err(Error::DeviceChanged);
        }
        let salt = b64(&file.personal.salt, "salt")?;
        let kek = personal_kek(&file.kdf, personal, &salt, device)?;
        match open_slot(&kek, &file.personal, AAD_PERSONAL)? {
            Some(dek) => Self::opened(path, file, dek),
            None => Err(record_failure(path, &mut file, Error::WrongPassword)),
        }
    }

    /// Unlock with the master key (another device, or a forgotten personal
    /// password) and set the personal password for this device.
    pub fn recover(path: &Path, master: &str, new_personal: &str, device: &Device) -> Result<Self> {
        if new_personal.is_empty() {
            return Err(Error::Format("the personal password can't be empty".into()));
        }
        let mut file = read_file(path)?;
        let salt = b64(&file.master.salt, "salt")?;
        let kek = file.kdf.derive(canonical_master(master).as_bytes(), &salt)?;
        let Some(dek) = open_slot(&kek, &file.master, AAD_MASTER)? else {
            return Err(record_failure(path, &mut file, Error::WrongMaster));
        };
        let mut vault = Self::opened(path, file, dek)?;
        vault.set_personal(new_personal, device)?;
        Ok(vault)
    }

    fn opened(path: &Path, file: VaultFile, dek: Zeroizing<[u8; 32]>) -> Result<Self> {
        let data = if file.data.ciphertext.is_empty() {
            Data::default()
        } else {
            let plain = open(&dek, &file.data.nonce, &file.data.ciphertext, AAD_DATA)?
                .ok_or_else(|| Error::Format("the data doesn't match its key (damaged file?)".into()))?;
            serde_json::from_slice(&plain).map_err(|e| Error::Format(e.to_string()))?
        };
        let mut vault = Self { path: path.to_path_buf(), file, dek, data };
        if vault.file.failures != 0 {
            vault.file.failures = 0;
            vault.save()?;
        }
        Ok(vault)
    }

    pub fn path(&self) -> &Path {
        &self.path
    }

    /// Encrypt and write. Every change goes through here.
    pub fn save(&mut self) -> Result<()> {
        let plain = Zeroizing::new(serde_json::to_vec(&self.data).map_err(|e| Error::Crypto(e.to_string()))?);
        let (nonce, ciphertext) = seal(&self.dek, &plain, AAD_DATA)?;
        self.file.data = Sealed { nonce, ciphertext };
        let text = serde_json::to_vec_pretty(&self.file).map_err(|e| Error::Crypto(e.to_string()))?;
        write_private(&self.path, &text)
    }

    pub fn check_master(&self, master: &str) -> bool {
        let Ok(salt) = b64(&self.file.master.salt, "salt") else { return false };
        let Ok(kek) = self.file.kdf.derive(canonical_master(master).as_bytes(), &salt) else { return false };
        matches!(open_slot(&kek, &self.file.master, AAD_MASTER), Ok(Some(_)))
    }

    /// New personal password, bound to `device`.
    pub fn set_personal(&mut self, personal: &str, device: &Device) -> Result<()> {
        if personal.is_empty() {
            return Err(Error::Format("the personal password can't be empty".into()));
        }
        let salt = random::<16>()?;
        let kek = personal_kek(&self.file.kdf, personal, &salt, device)?;
        self.file.personal = make_slot(&kek, salt, &self.dek, AAD_PERSONAL)?;
        self.file.device_tag = device.tag();
        self.save()
    }

    pub fn set_master(&mut self, current: &str, new: &str) -> Result<()> {
        if !self.check_master(current) {
            return Err(Error::WrongMaster);
        }
        if new.trim().is_empty() {
            return Err(Error::Format("the master key can't be empty".into()));
        }
        let salt = random::<16>()?;
        let kek = self.file.kdf.derive(canonical_master(new).as_bytes(), &salt)?;
        self.file.master = make_slot(&kek, salt, &self.dek, AAD_MASTER)?;
        self.save()
    }

    pub fn wipe_after(&self) -> u32 {
        self.file.wipe_after
    }

    pub fn set_wipe_after(&mut self, attempts: u32) -> Result<()> {
        self.file.wipe_after = attempts;
        self.save()
    }

    /// Copy the vault file into `dir` with a timestamp. A backup opens
    /// with the same passwords.
    pub fn backup_to_dir(&self, dir: &Path) -> Result<PathBuf> {
        let target = dir.join(format!("vault-{}.fmfa", timestamp()));
        self.backup_to(&target)?;
        Ok(target)
    }

    pub fn backup_to(&self, target: &Path) -> Result<()> {
        let text = std::fs::read(&self.path)?;
        write_private(target, &text)
    }
}

fn record_failure(path: &Path, file: &mut VaultFile, error: Error) -> Error {
    file.failures = file.failures.saturating_add(1);
    if file.wipe_after > 0 && file.failures >= file.wipe_after {
        return match wipe(path) {
            Ok(()) => Error::Wiped,
            Err(e) => e,
        };
    }
    match serde_json::to_vec_pretty(file) {
        Ok(text) => match write_private(path, &text) {
            Ok(()) => error,
            Err(e) => e,
        },
        Err(e) => Error::Crypto(e.to_string()),
    }
}

/// Replace the vault at `path` with `backup`. The current file is kept as
/// `<path>.before-restore`. The caller locks and asks for the password
/// again.
pub fn restore(path: &Path, backup: &Path) -> Result<()> {
    let text = std::fs::read_to_string(backup)?;
    parse_file(&text)?;
    if path.exists() {
        let mut keep = path.as_os_str().to_owned();
        keep.push(".before-restore");
        std::fs::copy(path, PathBuf::from(keep))?;
    }
    write_private(path, text.as_bytes())
}

/// `YYYYMMDD-HHMMSS` in UTC, without a date crate.
fn timestamp() -> String {
    let secs = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let (days, rem) = (secs / 86_400, secs % 86_400);
    // Howard Hinnant's civil_from_days.
    let z = days as i64 + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = yoe + era * 400 + i64::from(month <= 2);
    format!(
        "{year:04}{month:02}{day:02}-{:02}{:02}{:02}",
        rem / 3600,
        rem % 3600 / 60,
        rem % 60
    )
}

impl Zeroize for Data {
    fn zeroize(&mut self) {
        self.entries.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dir(test: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("furarchy-mfa-{}-{test}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn here() -> Device {
        Device::from_id("0123456789abcdef0123456789abcdef")
    }

    fn elsewhere() -> Device {
        Device::from_id("fedcba9876543210fedcba9876543210")
    }

    fn new_vault(path: &Path) -> Vault {
        Vault::create(path, "master key", "personal", &here(), KdfParams::insecure_fast()).unwrap()
    }

    #[test]
    fn create_save_unlock_round_trip() {
        let path = dir("roundtrip").join("vault.fmfa");
        let mut vault = new_vault(&path);
        vault.data.entries.push(Entry::new("GitHub", "JBSWY3DPEHPK3PXP").unwrap());
        vault.data.settings.lock_minutes = 9;
        vault.save().unwrap();
        drop(vault);

        let text = std::fs::read_to_string(&path).unwrap();
        assert!(!text.contains("JBSWY3DPEHPK3PXP") && !text.contains("GitHub"), "plaintext leaked");
        use std::os::unix::fs::PermissionsExt;
        assert_eq!(std::fs::metadata(&path).unwrap().permissions().mode() & 0o777, 0o600);

        let vault = Vault::unlock(&path, "personal", &here()).unwrap();
        assert_eq!(vault.data.entries[0].name, "GitHub");
        assert_eq!(vault.data.settings.lock_minutes, 9);
        assert!(Vault::create(&path, "m", "p", &here(), KdfParams::insecure_fast()).is_err());
    }

    #[test]
    fn wrong_password_and_other_device_are_told_apart() {
        let path = dir("device").join("vault.fmfa");
        new_vault(&path);
        assert!(matches!(Vault::unlock(&path, "nope", &here()), Err(Error::WrongPassword)));
        assert!(matches!(Vault::unlock(&path, "personal", &elsewhere()), Err(Error::DeviceChanged)));
        assert!(!info(&path, &elsewhere()).unwrap().this_device);
        assert_eq!(info(&path, &here()).unwrap().failures, 1);
    }

    #[test]
    fn master_key_moves_the_vault_to_a_new_device() {
        let path = dir("recover").join("vault.fmfa");
        let mut vault = new_vault(&path);
        vault.data.entries.push(Entry::new("Mail", "JBSWY3DPEHPK3PXP").unwrap());
        vault.save().unwrap();
        drop(vault);

        assert!(matches!(Vault::recover(&path, "wrong", "new", &elsewhere()), Err(Error::WrongMaster)));
        let vault = Vault::recover(&path, "master key", "new personal", &elsewhere()).unwrap();
        assert_eq!(vault.data.entries.len(), 1);
        drop(vault);
        // Now bound to the new device with the new password.
        assert!(Vault::unlock(&path, "new personal", &elsewhere()).is_ok());
        assert!(matches!(Vault::unlock(&path, "new personal", &here()), Err(Error::DeviceChanged)));
    }

    #[test]
    fn generated_master_keys_are_forgiving_to_type() {
        let key = generate_master_key().unwrap();
        assert_eq!(key.len(), 32 + 7);
        assert!(!key.contains(['0', 'O', '1', 'I', 'L']));
        let path = dir("generated").join("vault.fmfa");
        let vault = Vault::create(&path, &key, "p", &here(), KdfParams::insecure_fast()).unwrap();
        assert!(vault.check_master(&key.replace('-', "").to_lowercase()));
        assert!(!vault.check_master("something else"));
        assert_ne!(generate_master_key().unwrap(), key);
    }

    #[test]
    fn opt_in_wipe_after_failures_survives_restarts() {
        let path = dir("wipe").join("vault.fmfa");
        let mut vault = new_vault(&path);
        vault.set_wipe_after(3).unwrap();
        drop(vault);
        assert!(matches!(Vault::unlock(&path, "x", &here()), Err(Error::WrongPassword)));
        assert!(matches!(Vault::unlock(&path, "x", &here()), Err(Error::WrongPassword)));
        assert_eq!(info(&path, &here()).unwrap().failures, 2);
        // A success resets the count.
        drop(Vault::unlock(&path, "personal", &here()).unwrap());
        assert_eq!(info(&path, &here()).unwrap().failures, 0);
        for _ in 0..2 {
            let _ = Vault::unlock(&path, "x", &here());
        }
        assert!(matches!(Vault::unlock(&path, "x", &here()), Err(Error::Wiped)));
        assert!(!path.exists());
    }

    #[test]
    fn wipe_is_off_by_default() {
        let path = dir("nowipe").join("vault.fmfa");
        new_vault(&path);
        for _ in 0..12 {
            let _ = Vault::unlock(&path, "x", &here());
        }
        assert!(Vault::unlock(&path, "personal", &here()).is_ok());
    }

    #[test]
    fn backup_and_restore() {
        let base = dir("backup");
        let path = base.join("vault.fmfa");
        let mut vault = new_vault(&path);
        vault.data.entries.push(Entry::new("A", "JBSWY3DPEHPK3PXP").unwrap());
        vault.save().unwrap();
        let backup = vault.backup_to_dir(&base.join("backups")).unwrap();
        vault.data.entries.clear();
        vault.save().unwrap();
        drop(vault);

        assert!(restore(&path, &base.join("missing")).is_err());
        std::fs::write(base.join("junk"), "{}").unwrap();
        assert!(matches!(restore(&path, &base.join("junk")), Err(Error::Format(_))));
        restore(&path, &backup).unwrap();
        assert!(base.join("vault.fmfa.before-restore").exists());
        assert_eq!(Vault::unlock(&path, "personal", &here()).unwrap().data.entries.len(), 1);
    }

    #[test]
    fn changing_keys() {
        let path = dir("change").join("vault.fmfa");
        let mut vault = new_vault(&path);
        assert!(matches!(vault.set_master("bad", "new master"), Err(Error::WrongMaster)));
        vault.set_master("master key", "new master").unwrap();
        vault.set_personal("new personal", &here()).unwrap();
        drop(vault);
        assert!(Vault::unlock(&path, "new personal", &here()).is_ok());
        assert!(Vault::recover(&path, "new master", "p2", &here()).is_ok());
    }

    #[test]
    fn tampering_is_detected() {
        let path = dir("tamper").join("vault.fmfa");
        let mut vault = new_vault(&path);
        vault.data.entries.push(Entry::new("A", "JBSWY3DPEHPK3PXP").unwrap());
        vault.save().unwrap();
        drop(vault);
        let mut file: serde_json::Value = serde_json::from_str(&std::fs::read_to_string(&path).unwrap()).unwrap();
        let ct = file["data"]["ciphertext"].as_str().unwrap().to_string();
        let mut bytes = BASE64.decode(ct.as_bytes()).unwrap();
        bytes[0] ^= 1;
        file["data"]["ciphertext"] = BASE64.encode(&bytes).into();
        std::fs::write(&path, file.to_string()).unwrap();
        assert!(matches!(Vault::unlock(&path, "personal", &here()), Err(Error::Format(_))));
    }

    #[test]
    fn timestamp_shape() {
        let t = timestamp();
        assert_eq!(t.len(), 15);
        assert_eq!(&t[8..9], "-");
    }
}
