//! One account: its secret and code parameters, plus `otpauth://` links
//! (the format QR codes carry) and the LupusGuard plain-text format.

use crate::totp::{self, Algorithm};
use serde::{Deserialize, Serialize};
use zeroize::{Zeroize, ZeroizeOnDrop};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, Zeroize, ZeroizeOnDrop)]
#[serde(rename_all = "camelCase")]
pub struct Entry {
    /// What the list shows, e.g. "GitHub" or "GitHub (work)".
    pub name: String,
    /// Issuer from the link, if any.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub issuer: String,
    /// Canonical Base32.
    pub secret: String,
    #[serde(default = "default_digits")]
    pub digits: u32,
    #[serde(default = "default_period")]
    pub period: u32,
    #[serde(default)]
    #[zeroize(skip)]
    pub algorithm: Algorithm,
}

fn default_digits() -> u32 {
    6
}
fn default_period() -> u32 {
    30
}

impl Entry {
    /// A standard 6-digit, 30-second, SHA-1 entry. `secret` is normalized.
    pub fn new(name: &str, secret: &str) -> Result<Self, String> {
        let name = name.trim();
        if name.is_empty() {
            return Err("the name is empty".into());
        }
        Ok(Self {
            name: name.to_string(),
            issuer: String::new(),
            secret: totp::normalize_secret(secret)?,
            digits: 6,
            period: 30,
            algorithm: Algorithm::Sha1,
        })
    }

    pub fn code_at(&self, now: u64) -> String {
        let key = totp::decode_secret(&self.secret).unwrap_or_default();
        totp::totp(&key, now, self.period, self.digits, self.algorithm)
    }

    /// `otpauth://totp/Issuer:name?secret=...&issuer=...`
    pub fn to_uri(&self) -> String {
        let issuer = if self.issuer.is_empty() { &self.name } else { &self.issuer };
        let mut uri = format!(
            "otpauth://totp/{}:{}?secret={}&issuer={}",
            encode(issuer),
            encode(&self.name),
            self.secret,
            encode(issuer)
        );
        if self.algorithm != Algorithm::Sha1 {
            uri.push_str(&format!("&algorithm={}", self.algorithm.name()));
        }
        if self.digits != 6 {
            uri.push_str(&format!("&digits={}", self.digits));
        }
        if self.period != 30 {
            uri.push_str(&format!("&period={}", self.period));
        }
        uri
    }

    /// Parse an `otpauth://totp/...` link. HOTP links are refused: they
    /// need a counter kept in sync, which this app doesn't do.
    pub fn from_uri(uri: &str) -> Result<Self, String> {
        let rest = uri
            .trim()
            .strip_prefix("otpauth://")
            .ok_or("not an otpauth:// link")?;
        let (kind, rest) = rest.split_once('/').ok_or("the link has no label")?;
        if !kind.eq_ignore_ascii_case("totp") {
            return Err(format!("{kind} links are not supported, only totp"));
        }
        let (label, query) = rest.split_once('?').unwrap_or((rest, ""));
        let label = decode(label)?;
        let (label_issuer, account) = match label.split_once(':') {
            Some((issuer, account)) => (issuer.trim().to_string(), account.trim().to_string()),
            None => (String::new(), label.trim().to_string()),
        };
        let mut secret = None;
        let mut issuer = label_issuer;
        let mut digits = 6;
        let mut period = 30;
        let mut algorithm = Algorithm::Sha1;
        for pair in query.split('&').filter(|p| !p.is_empty()) {
            let (key, value) = pair.split_once('=').unwrap_or((pair, ""));
            let value = decode(value)?;
            match key.to_ascii_lowercase().as_str() {
                "secret" => secret = Some(totp::normalize_secret(&value)?),
                "issuer" => issuer = value,
                "digits" => {
                    digits = value.parse().ok().filter(|d| (6..=9).contains(d)).ok_or("digits must be 6 to 9")?
                }
                "period" => {
                    period = value.parse().ok().filter(|p| *p > 0).ok_or("period must be a positive number")?
                }
                "algorithm" => {
                    algorithm = Algorithm::parse(&value).ok_or(format!("unknown algorithm {value}"))?
                }
                _ => {}
            }
        }
        let secret = secret.ok_or("the link has no secret")?;
        // The list shows "Issuer (account)", or whichever exists.
        let name = match (issuer.is_empty(), account.is_empty()) {
            (false, false) if issuer != account => format!("{issuer} ({account})"),
            (false, _) => issuer.clone(),
            (true, false) => account,
            (true, true) => return Err("the link has neither a name nor an issuer".into()),
        };
        Ok(Self { name, issuer, secret, digits, period, algorithm })
    }
}

/// Read entries from text: one per line, either an `otpauth://` link or
/// LupusGuard's `name: SECRET`. Blank lines are skipped. Returns the good
/// entries and one message per bad line.
pub fn parse_plain(text: &str) -> (Vec<Entry>, Vec<String>) {
    let mut entries = Vec::new();
    let mut errors = Vec::new();
    for (number, line) in text.lines().enumerate() {
        let line = line.trim();
        if line.is_empty() {
            continue;
        }
        let parsed = if line.starts_with("otpauth://") {
            Entry::from_uri(line)
        } else {
            match line.rsplit_once(':') {
                Some((name, secret)) => Entry::new(name, secret),
                None => Err("expected `name: SECRET` or an otpauth:// link".into()),
            }
        };
        match parsed {
            Ok(entry) => entries.push(entry),
            Err(error) => errors.push(format!("line {}: {error}", number + 1)),
        }
    }
    (entries, errors)
}

/// LupusGuard's export format: `name: SECRET`, one per line. Entries with
/// non-default parameters are written as links so nothing is lost.
pub fn to_plain(entries: &[Entry]) -> String {
    let mut out = String::new();
    for entry in entries {
        if entry.digits == 6 && entry.period == 30 && entry.algorithm == Algorithm::Sha1 && entry.issuer.is_empty() {
            out.push_str(&format!("{}: {}\n", entry.name, entry.secret));
        } else {
            out.push_str(&entry.to_uri());
            out.push('\n');
        }
    }
    out
}

fn encode(text: &str) -> String {
    let mut out = String::new();
    for byte in text.bytes() {
        match byte {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => out.push(byte as char),
            _ => out.push_str(&format!("%{byte:02X}")),
        }
    }
    out
}

fn decode(text: &str) -> Result<String, String> {
    let bytes = text.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        match bytes[i] {
            b'%' => {
                let hex = text.get(i + 1..i + 3).ok_or("bad %-escape in the link")?;
                out.push(u8::from_str_radix(hex, 16).map_err(|_| "bad %-escape in the link")?);
                i += 3;
            }
            b'+' => {
                out.push(b' ');
                i += 1;
            }
            byte => {
                out.push(byte);
                i += 1;
            }
        }
    }
    String::from_utf8(out).map_err(|_| "the link is not UTF-8".into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uri_round_trip() {
        let uri = "otpauth://totp/ACME%20Co:john.doe%40email.com?secret=HXDMVJECJJWSRB3HWIZR4IFUGFTMXBOZ&issuer=ACME%20Co&algorithm=SHA256&digits=8&period=60";
        let entry = Entry::from_uri(uri).unwrap();
        assert_eq!(entry.name, "ACME Co (john.doe@email.com)");
        assert_eq!(entry.issuer, "ACME Co");
        assert_eq!((entry.digits, entry.period, entry.algorithm), (8, 60, Algorithm::Sha256));
        let again = Entry::from_uri(&entry.to_uri()).unwrap();
        assert_eq!(again.secret, entry.secret);
        assert_eq!((again.digits, again.period, again.algorithm), (8, 60, Algorithm::Sha256));
    }

    #[test]
    fn uri_errors_say_why() {
        assert!(Entry::from_uri("otpauth://hotp/x?secret=JBSWY3DPEHPK3PXP").unwrap_err().contains("hotp"));
        assert!(Entry::from_uri("otpauth://totp/x").unwrap_err().contains("no secret"));
        assert!(Entry::from_uri("https://example.com").is_err());
    }

    #[test]
    fn plain_text_like_lupusguard() {
        let (entries, errors) = parse_plain("GitHub: JBSWY3DPEHPK3PXP\n\nbad line\nMail: jbsw y3dp ehpk 3pxp\nx: 1111\n");
        assert_eq!(entries.len(), 2);
        assert_eq!(entries[1].secret, "JBSWY3DPEHPK3PXP");
        assert_eq!(errors.len(), 2);
        assert!(errors[0].starts_with("line 3:"));
        assert_eq!(to_plain(&entries), "GitHub: JBSWY3DPEHPK3PXP\nMail: JBSWY3DPEHPK3PXP\n");
    }

    #[test]
    fn known_code() {
        // RFC 6238 seed as Base32, 8 digits.
        let mut entry = Entry::new("rfc", "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ").unwrap();
        entry.digits = 8;
        assert_eq!(entry.code_at(59), "94287082");
    }
}
