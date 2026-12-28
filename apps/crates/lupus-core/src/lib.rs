//! # lupus-core
//!
//! Lupus Guard (once "FurArchy MFA") without a window: TOTP codes, `otpauth://` links, the
//! encrypted vault, and import from LupusGuard 2FA. The app
//! (`lupus-guard`) and any later integration build on
//! this.

pub mod entry;
pub mod legacy;
pub mod totp;
pub mod vault;

pub use entry::Entry;
pub use vault::{Device, Error, KdfParams, Settings, Vault};

/// Where the vault lives unless `--vault` or `FURARCHY_MFA_VAULT` says
/// otherwise: `$XDG_DATA_HOME/furarchy/mfa/vault.fmfa`.
pub fn default_vault_path() -> Option<std::path::PathBuf> {
    if let Some(path) = std::env::var_os("FURARCHY_MFA_VAULT").filter(|p| !p.is_empty()) {
        return Some(path.into());
    }
    let data = std::env::var_os("XDG_DATA_HOME")
        .filter(|p| !p.is_empty())
        .map(std::path::PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| std::path::PathBuf::from(h).join(".local/share")))?;
    Some(data.join("furarchy/mfa/vault.fmfa"))
}

/// Unix time now, in seconds.
pub fn now() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}
