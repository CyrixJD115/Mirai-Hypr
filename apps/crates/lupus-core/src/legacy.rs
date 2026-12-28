//! Read LupusGuard 2FA vaults (the Python app this replaces).
//!
//! LupusGuard kept four files next to the program: `salt.cyx` (16 bytes),
//! `hw_ref.cyx`, `settings.cyx`, `secrets.cyx`; or one merged backup
//! (`backup_*.cyx`, JSON of base64 file contents). Each sealed blob is
//! `nonce(12) || AES-256-GCM ciphertext`. Keys are PBKDF2-HMAC-SHA256 with
//! the shared salt:
//! - `hw_ref` = AES(PBKDF2(master, 480k), hardware token)
//! - `secrets` = AES(PBKDF2(personal, 240k), AES(PBKDF2(token, 240k), json))
//!
//! The hardware token can't be recomputed reliably (it hashed the host
//! name, CPU string, RAM size and MAC), so import asks for both keys: the
//! master key unlocks the stored token. Nothing is written back.

use crate::entry::Entry;
use aes_gcm::aead::Aead;
use aes_gcm::{Aes256Gcm, KeyInit, Nonce};
use data_encoding::BASE64;
use hmac::{Hmac, Mac};
use sha2::Sha256;
use std::path::Path;
use zeroize::Zeroizing;

const MASTER_ITERATIONS: u32 = 480_000;
const PERSONAL_ITERATIONS: u32 = 240_000;

/// PBKDF2-HMAC-SHA256 with a 32-byte output (one block).
fn pbkdf2_sha256(password: &[u8], salt: &[u8], iterations: u32) -> Zeroizing<[u8; 32]> {
    let prf = <Hmac<Sha256> as KeyInit>::new_from_slice(password).expect("any key length");
    let mut u = prf.clone().chain_update(salt).chain_update(1u32.to_be_bytes()).finalize().into_bytes();
    let mut out = Zeroizing::new([0u8; 32]);
    out.copy_from_slice(&u);
    for _ in 1..iterations {
        u = prf.clone().chain_update(u).finalize().into_bytes();
        for (o, b) in out.iter_mut().zip(u.iter()) {
            *o ^= b;
        }
    }
    out
}

fn open(blob: &[u8], key: &[u8; 32]) -> Option<Zeroizing<Vec<u8>>> {
    if blob.len() < 12 + 16 {
        return None;
    }
    let (nonce, ciphertext) = blob.split_at(12);
    let cipher = Aes256Gcm::new_from_slice(key).ok()?;
    let nonce = Nonce::try_from(nonce).ok()?;
    cipher.decrypt(&nonce, ciphertext).ok().map(Zeroizing::new)
}

/// The four parts of a LupusGuard vault.
pub struct Parts {
    pub salt: Vec<u8>,
    pub hw_ref: Vec<u8>,
    pub secrets: Vec<u8>,
}

impl Parts {
    /// From LupusGuard's folder (where `LupusG2FA.py` ran).
    pub fn from_dir(dir: &Path) -> Result<Self, String> {
        let read = |name: &str| {
            std::fs::read(dir.join(name)).map_err(|e| format!("{}: {e}", dir.join(name).display()))
        };
        Ok(Self { salt: read("salt.cyx")?, hw_ref: read("hw_ref.cyx")?, secrets: read("secrets.cyx")? })
    }

    /// From a merged backup file (`backup_*.cyx`).
    pub fn from_backup(path: &Path) -> Result<Self, String> {
        let text = std::fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        let json: serde_json::Value =
            serde_json::from_str(&text).map_err(|_| "not a LupusGuard backup (not JSON)".to_string())?;
        let field = |name: &str| -> Result<Vec<u8>, String> {
            let text = json[name].as_str().ok_or(format!("the backup has no {name}"))?;
            BASE64.decode(text.as_bytes()).map_err(|_| format!("{name} is not base64"))
        };
        Ok(Self { salt: field("salt")?, hw_ref: field("hw_ref")?, secrets: field("secrets")? })
    }

    /// From a folder or a backup file, whichever `path` is.
    pub fn from_path(path: &Path) -> Result<Self, String> {
        if path.is_dir() {
            Self::from_dir(path)
        } else {
            Self::from_backup(path)
        }
    }

    /// Decrypt the accounts, in LupusGuard's order.
    pub fn decrypt(&self, personal: &str, master: &str) -> Result<Vec<Entry>, String> {
        let m_key = pbkdf2_sha256(master.as_bytes(), &self.salt, MASTER_ITERATIONS);
        let token = open(&self.hw_ref, &m_key).ok_or("wrong master key (or not a LupusGuard vault)")?;
        let p_key = pbkdf2_sha256(personal.as_bytes(), &self.salt, PERSONAL_ITERATIONS);
        let inner = open(&self.secrets, &p_key).ok_or("wrong personal password")?;
        let hw_key = pbkdf2_sha256(&token, &self.salt, PERSONAL_ITERATIONS);
        let raw = open(&inner, &hw_key).ok_or("the vault is damaged (inner layer doesn't open)")?;
        let json: serde_json::Map<String, serde_json::Value> =
            serde_json::from_slice(&raw).map_err(|e| format!("unexpected content: {e}"))?;
        let mut entries = Vec::new();
        for (name, value) in json {
            let secret = value["secret"].as_str().ok_or(format!("{name} has no secret"))?;
            entries.push(Entry::new(&name, secret).map_err(|e| format!("{name}: {e}"))?);
        }
        Ok(entries)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pbkdf2_matches_the_reference() {
        // RFC 7914 section 11 (PBKDF2-HMAC-SHA256, first 32 bytes).
        let out = pbkdf2_sha256(b"passwd", b"salt", 1);
        assert_eq!(
            data_encoding::HEXLOWER.encode(out.as_ref()),
            "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc"
        );
    }

    /// A vault written by the real LupusGuard code (its crypto functions,
    /// run with Python `cryptography`; see tests/fixtures/README.md).
    #[test]
    fn opens_a_real_lupusguard_vault() {
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/lupusguard");
        let parts = Parts::from_dir(&dir).unwrap();
        assert!(parts.decrypt("personal-pw", "wrong").unwrap_err().contains("master"));
        assert!(parts.decrypt("wrong", "master-pw").unwrap_err().contains("personal"));
        let entries = parts.decrypt("personal-pw", "master-pw").unwrap();
        let names: Vec<&str> = entries.iter().map(|e| e.name.as_str()).collect();
        assert_eq!(names, ["Zeta", "GitHub", "Mail"]);
        assert_eq!(entries[1].secret, "JBSWY3DPEHPK3PXP");

        let backup = Parts::from_backup(&dir.join("backup_20251101_120000.cyx")).unwrap();
        assert_eq!(backup.decrypt("personal-pw", "master-pw").unwrap().len(), 3);
    }
}
