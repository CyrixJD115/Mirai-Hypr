//! What the app does, without a window: `app.rs` only shows it
//! and calls in here, so all of it is testable.

use lupus_core::{legacy, vault, Device, Entry, Error, KdfParams, Settings, Vault};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum State {
    /// No vault yet.
    Setup,
    /// A vault for this device, locked.
    Locked,
    /// A vault set up on another device: needs the master key once.
    Moved,
    Open,
    /// Can't work at all (no machine id, unreadable vault, ...).
    Broken(String),
}

#[derive(Clone, Debug, PartialEq)]
pub struct Row {
    pub name: String,
    pub issuer: String,
    pub code: String,
    pub period: u32,
}

pub struct Session {
    path: PathBuf,
    device: Result<Device, String>,
    kdf: KdfParams,
    vault: Option<Vault>,
    last_activity: Instant,
}

fn message(error: Error) -> String {
    error.to_string()
}

impl Session {
    pub fn new(path: PathBuf, device: Result<Device, String>, kdf: KdfParams) -> Self {
        Self { path, device, kdf, vault: None, last_activity: Instant::now() }
    }

    /// The real thing: default vault path (or `FURARCHY_MFA_VAULT`) and
    /// this machine.
    pub fn for_this_machine() -> Self {
        let path = lupus_core::default_vault_path().unwrap_or_else(|| PathBuf::from("vault.fmfa"));
        let device = Device::current().map_err(|e| format!("can't identify this device: {e}"));
        Self::new(path, device, KdfParams::default())
    }

    pub fn path(&self) -> &Path {
        &self.path
    }

    fn device(&self) -> Result<&Device, String> {
        self.device.as_ref().map_err(Clone::clone)
    }

    pub fn state(&self) -> State {
        if self.vault.is_some() {
            return State::Open;
        }
        let device = match self.device() {
            Ok(device) => device,
            Err(error) => return State::Broken(error),
        };
        if !Vault::exists(&self.path) {
            return State::Setup;
        }
        match vault::info(&self.path, device) {
            Ok(info) if info.this_device => State::Locked,
            Ok(_) => State::Moved,
            Err(error) => State::Broken(format!("{}: {error}", self.path.display())),
        }
    }

    fn open(&mut self) -> Result<&mut Vault, String> {
        self.vault.as_mut().ok_or_else(|| "locked".to_string())
    }

    pub fn create(&mut self, master: &str, personal: &str) -> Result<(), String> {
        let device = self.device()?.clone();
        self.vault = Some(Vault::create(&self.path, master, personal, &device, self.kdf).map_err(message)?);
        self.touch();
        Ok(())
    }

    pub fn unlock(&mut self, personal: &str) -> Result<(), String> {
        let device = self.device()?.clone();
        self.vault = Some(Vault::unlock(&self.path, personal, &device).map_err(message)?);
        self.touch();
        Ok(())
    }

    /// Master key + a (new) personal password for this device.
    pub fn recover(&mut self, master: &str, personal: &str) -> Result<(), String> {
        let device = self.device()?.clone();
        self.vault = Some(Vault::recover(&self.path, master, personal, &device).map_err(message)?);
        self.touch();
        Ok(())
    }

    /// Drop the vault: keys and secrets are zeroed.
    pub fn lock(&mut self) {
        self.vault = None;
    }

    pub fn touch(&mut self) {
        self.last_activity = Instant::now();
    }

    pub fn auto_lock_due(&self, now: Instant) -> bool {
        match &self.vault {
            Some(vault) if vault.data.settings.auto_lock => {
                let limit = Duration::from_secs(u64::from(vault.data.settings.lock_minutes.max(1)) * 60);
                now.duration_since(self.last_activity) >= limit
            }
            _ => false,
        }
    }

    /// What the window lists. Names and current codes, never the secrets.
    pub fn rows(&self, now: u64) -> Vec<Row> {
        let entries = self.vault.iter().flat_map(|v| &v.data.entries);
        entries.map(|e| Row { name: e.name.clone(), issuer: e.issuer.clone(), code: e.code_at(now), period: e.period }).collect()
    }

    /// The list as JSON for the terminal: name, issuer, code, seconds left, period.
    pub fn entries_json(&self, now: u64) -> String {
        let Some(vault) = &self.vault else { return "[]".into() };
        let list: Vec<serde_json::Value> = vault
            .data
            .entries
            .iter()
            .map(|entry| {
                serde_json::json!({
                    "name": entry.name,
                    "issuer": entry.issuer,
                    "code": entry.code_at(now),
                    "left": lupus_core::totp::seconds_left(now, entry.period),
                    "period": entry.period,
                })
            })
            .collect();
        serde_json::Value::Array(list).to_string()
    }

    pub fn code(&self, index: usize, now: u64) -> Option<String> {
        self.vault.as_ref()?.data.entries.get(index).map(|e| e.code_at(now))
    }

    pub fn uri(&self, index: usize) -> Option<String> {
        self.vault.as_ref()?.data.entries.get(index).map(Entry::to_uri)
    }

    /// Add from a name and a secret, or from an `otpauth://` link (then
    /// the name may be empty).
    pub fn add(&mut self, name: &str, secret_or_link: &str) -> Result<(), String> {
        let mut entry = if secret_or_link.trim().starts_with("otpauth://") {
            Entry::from_uri(secret_or_link)?
        } else {
            Entry::new(name, secret_or_link)?
        };
        if !name.trim().is_empty() {
            entry.name = name.trim().to_string();
        }
        let vault = self.open()?;
        if vault.data.entries.iter().any(|e| e.name == entry.name) {
            return Err(format!("there is already an entry called {}", entry.name));
        }
        vault.data.entries.push(entry);
        vault.save().map_err(message)
    }

    /// Merge imported entries: the same name and secret is skipped, a
    /// name clash with another secret gets " (imported)".
    fn merge(&mut self, entries: Vec<Entry>) -> Result<(usize, usize), String> {
        let vault = self.open()?;
        let (mut added, mut skipped) = (0, 0);
        for mut entry in entries {
            if vault.data.entries.iter().any(|e| e.name == entry.name && e.secret == entry.secret) {
                skipped += 1;
                continue;
            }
            while vault.data.entries.iter().any(|e| e.name == entry.name) {
                entry.name.push_str(" (imported)");
            }
            vault.data.entries.push(entry);
            added += 1;
        }
        vault.save().map_err(message)?;
        Ok((added, skipped))
    }

    /// Lines of `name: SECRET` (LupusGuard export) or `otpauth://` links.
    pub fn import_text(&mut self, text: &str) -> Result<String, String> {
        let (entries, errors) = lupus_core::entry::parse_plain(text);
        if entries.is_empty() {
            return Err(match errors.first() {
                Some(first) => format!("nothing to import ({first})"),
                None => "nothing to import".into(),
            });
        }
        let (added, skipped) = self.merge(entries)?;
        let mut summary = format!("Imported {added}");
        if skipped > 0 {
            summary.push_str(&format!(", {skipped} already here"));
        }
        if !errors.is_empty() {
            summary.push_str(&format!("; skipped {}: {}", errors.len(), errors.join("; ")));
        }
        Ok(summary)
    }

    /// A LupusGuard folder or `backup_*.cyx`, with its two passwords.
    pub fn import_lupusguard(&mut self, path: &Path, personal: &str, master: &str) -> Result<String, String> {
        self.open()?;
        let entries = legacy::Parts::from_path(path)?.decrypt(personal, master)?;
        let (added, skipped) = self.merge(entries)?;
        Ok(if skipped > 0 {
            format!("Imported {added} from LupusGuard, {skipped} already here")
        } else {
            format!("Imported {added} from LupusGuard")
        })
    }

    pub fn rename(&mut self, index: usize, name: &str) -> Result<(), String> {
        let name = name.trim();
        if name.is_empty() {
            return Err("the name is empty".into());
        }
        let vault = self.open()?;
        if vault.data.entries.iter().enumerate().any(|(i, e)| i != index && e.name == name) {
            return Err(format!("there is already an entry called {name}"));
        }
        let entry = vault.data.entries.get_mut(index).ok_or("no such entry")?;
        entry.name = name.to_string();
        vault.save().map_err(message)
    }

    pub fn remove(&mut self, index: usize) -> Result<(), String> {
        let vault = self.open()?;
        if index >= vault.data.entries.len() {
            return Err("no such entry".into());
        }
        vault.data.entries.remove(index);
        vault.save().map_err(message)
    }

    pub fn move_entry(&mut self, from: usize, to: usize) -> Result<(), String> {
        let vault = self.open()?;
        let len = vault.data.entries.len();
        if from >= len || to >= len {
            return Err("no such entry".into());
        }
        let entry = vault.data.entries.remove(from);
        vault.data.entries.insert(to, entry);
        vault.save().map_err(message)
    }

    /// All secrets as text. Needs the master key, like LupusGuard.
    pub fn export_plain(&self, master: &str) -> Result<String, String> {
        let vault = self.vault.as_ref().ok_or("locked")?;
        if !vault.check_master(master) {
            return Err(message(Error::WrongMaster));
        }
        Ok(lupus_core::entry::to_plain(&vault.data.entries))
    }

    /// Copy the encrypted vault: to `target`, or with a timestamp into the
    /// `backups/` folder next to it.
    pub fn backup(&self, target: Option<&Path>) -> Result<PathBuf, String> {
        let vault = self.vault.as_ref().ok_or("locked")?;
        match target {
            Some(target) => vault.backup_to(target).map(|_| target.to_path_buf()).map_err(message),
            None => {
                let dir = self.path.parent().unwrap_or(Path::new(".")).join("backups");
                vault.backup_to_dir(&dir).map_err(message)
            }
        }
    }

    /// Replace the vault with a backup, then lock: it opens with the
    /// backup's passwords.
    pub fn restore(&mut self, from: &Path) -> Result<(), String> {
        vault::restore(&self.path, from).map_err(message)?;
        self.lock();
        Ok(())
    }

    pub fn settings(&self) -> Option<(Settings, u32)> {
        let vault = self.vault.as_ref()?;
        Some((vault.data.settings.clone(), vault.wipe_after()))
    }

    pub fn set_settings(&mut self, settings: Settings, wipe_after: u32) -> Result<(), String> {
        let vault = self.open()?;
        vault.data.settings = settings;
        vault.save().map_err(message)?;
        vault.set_wipe_after(wipe_after).map_err(message)
    }

    pub fn change_personal(&mut self, personal: &str) -> Result<(), String> {
        let device = self.device()?.clone();
        self.open()?.set_personal(personal, &device).map_err(message)
    }

    pub fn change_master(&mut self, current: &str, new: &str) -> Result<(), String> {
        self.open()?.set_master(current, new).map_err(message)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn session(test: &str, device: &str) -> Session {
        let dir = std::env::temp_dir().join(format!("furarchy-mfa-app-{}-{test}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        Session::new(dir.join("vault.fmfa"), Ok(Device::from_id(device)), KdfParams::insecure_fast())
    }

    fn fresh(test: &str) -> Session {
        let dir = std::env::temp_dir().join(format!("furarchy-mfa-app-{}-{test}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        session(test, "this-device")
    }

    #[test]
    fn states_follow_the_vault() {
        let mut s = fresh("states");
        assert_eq!(s.state(), State::Setup);
        s.create("master", "personal").unwrap();
        assert_eq!(s.state(), State::Open);
        s.lock();
        assert_eq!(s.state(), State::Locked);
        assert!(s.unlock("bad").unwrap_err().contains("wrong personal"));
        s.unlock("personal").unwrap();
        s.lock();

        let mut other = session("states", "other-device");
        assert_eq!(other.state(), State::Moved);
        other.recover("master", "new").unwrap();
        assert_eq!(other.state(), State::Open);

        let broken = Session::new(PathBuf::from("/nonexistent/v"), Err("no machine id".into()), KdfParams::insecure_fast());
        assert_eq!(broken.state(), State::Broken("no machine id".into()));
    }

    #[test]
    fn editing_entries() {
        let mut s = fresh("edit");
        s.create("master", "personal").unwrap();
        s.add("GitHub", "JBSWY3DPEHPK3PXP").unwrap();
        assert!(s.add("GitHub", "JBSWY3DPEHPK3PXP").unwrap_err().contains("already"));
        assert!(s.add("Bad", "123").is_err());
        s.add("", "otpauth://totp/ACME:me?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=ACME").unwrap();
        s.add("Mail", "KRSXG5CTMVRXEZLUKN2XAZLSKNSWG4TFOQ").unwrap();
        s.move_entry(2, 0).unwrap();
        s.rename(1, "GitHub (work)").unwrap();
        assert!(s.rename(1, "Mail").is_err());
        s.remove(2).unwrap();
        let list: serde_json::Value = serde_json::from_str(&s.entries_json(59)).unwrap();
        let names: Vec<&str> = list.as_array().unwrap().iter().map(|e| e["name"].as_str().unwrap()).collect();
        assert_eq!(names, ["Mail", "GitHub (work)"]);
        assert_eq!(list[0]["left"], 1);
        assert_eq!(s.rows(59)[0].code, s.code(0, 59).unwrap());
        assert!(s.uri(1).unwrap().starts_with("otpauth://totp/GitHub%20%28work%29"));

        // Survives a lock.
        s.lock();
        assert_eq!(s.entries_json(0), "[]");
        s.unlock("personal").unwrap();
        assert_eq!(s.code(0, 59).unwrap().len(), 6);
    }

    #[test]
    fn import_export_and_lupusguard() {
        let mut s = fresh("import");
        s.create("master", "personal").unwrap();
        let summary = s.import_text("GitHub: JBSWY3DPEHPK3PXP\nnonsense\n").unwrap();
        assert!(summary.starts_with("Imported 1; skipped 1: line 2"), "{summary}");
        assert!(s.export_plain("wrong").is_err());
        assert_eq!(s.export_plain("master").unwrap(), "GitHub: JBSWY3DPEHPK3PXP\n");

        let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("../crates/lupus-core/tests/fixtures/lupusguard");
        assert!(s.import_lupusguard(&fixture, "personal-pw", "nope").is_err());
        let summary = s.import_lupusguard(&fixture, "personal-pw", "master-pw").unwrap();
        assert_eq!(summary, "Imported 2 from LupusGuard, 1 already here");
        let again = s.import_lupusguard(&fixture.join("backup_20251101_120000.cyx"), "personal-pw", "master-pw");
        assert_eq!(again.unwrap(), "Imported 0 from LupusGuard, 3 already here");
    }

    #[test]
    fn auto_lock_and_settings() {
        let mut s = fresh("autolock");
        s.create("master", "personal").unwrap();
        let later = Instant::now() + Duration::from_secs(5 * 60 + 1);
        assert!(s.auto_lock_due(later));
        s.set_settings(Settings { auto_lock: false, lock_minutes: 5, clipboard_seconds: 0 }, 5).unwrap();
        assert!(!s.auto_lock_due(later));
        s.lock();
        s.unlock("personal").unwrap();
        let (settings, wipe_after) = s.settings().unwrap();
        assert!(!settings.auto_lock);
        assert_eq!(wipe_after, 5);
    }

    #[test]
    fn backup_restore_and_key_changes() {
        let mut s = fresh("backup");
        s.create("master", "personal").unwrap();
        s.add("A", "JBSWY3DPEHPK3PXP").unwrap();
        let backup = s.backup(None).unwrap();
        assert!(backup.starts_with(s.path().parent().unwrap().join("backups")));
        s.remove(0).unwrap();
        s.change_personal("personal 2").unwrap();
        s.change_master("master", "master 2").unwrap();
        s.restore(&backup).unwrap();
        assert_eq!(s.state(), State::Locked);
        // The backup has the old passwords.
        s.unlock("personal").unwrap();
        assert!(s.entries_json(0).contains("\"A\""));
    }
}
