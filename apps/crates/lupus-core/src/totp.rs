//! TOTP (RFC 6238) on top of HOTP (RFC 4226), plus Base32 secrets.

use hmac::{Hmac, KeyInit, Mac};
use serde::{Deserialize, Serialize};

/// The HMAC hash. SHA-1 is what almost every service uses.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "UPPERCASE")]
pub enum Algorithm {
    #[default]
    Sha1,
    Sha256,
    Sha512,
}

impl Algorithm {
    pub fn name(self) -> &'static str {
        match self {
            Self::Sha1 => "SHA1",
            Self::Sha256 => "SHA256",
            Self::Sha512 => "SHA512",
        }
    }

    pub fn parse(text: &str) -> Option<Self> {
        match text.to_ascii_uppercase().replace('-', "").as_str() {
            "SHA1" => Some(Self::Sha1),
            "SHA256" => Some(Self::Sha256),
            "SHA512" => Some(Self::Sha512),
            _ => None,
        }
    }
}

/// Normalize a secret as people paste it: spaces, dashes, lower case and
/// `=` padding are accepted. Returns the canonical upper-case form, or an
/// error that says what is wrong.
pub fn normalize_secret(input: &str) -> Result<String, String> {
    let secret: String = input
        .chars()
        .filter(|c| !c.is_whitespace() && *c != '-')
        .map(|c| c.to_ascii_uppercase())
        .collect();
    let secret = secret.trim_end_matches('=').to_string();
    if secret.is_empty() {
        return Err("the secret is empty".into());
    }
    if let Some(bad) = secret.chars().find(|c| !matches!(c, 'A'..='Z' | '2'..='7')) {
        return Err(format!("'{bad}' is not a Base32 character (A-Z, 2-7)"));
    }
    let bytes = decode_secret(&secret).ok_or("the secret is not valid Base32")?;
    if bytes.len() < 10 {
        // RFC 4226 asks for at least 128 bits, recommends 160; services
        // in the wild go as low as 80. Below that it is a typo.
        return Err("the secret is too short (under 80 bits)".into());
    }
    Ok(secret)
}

/// Base32 (RFC 4648) without padding; tolerant of trailing bits, as the
/// services that hand out odd-length secrets expect.
pub fn decode_secret(secret: &str) -> Option<Vec<u8>> {
    let mut spec = data_encoding::Specification::new();
    spec.symbols.push_str("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567");
    spec.check_trailing_bits = false;
    let encoding = spec.encoding().ok()?;
    encoding.decode(secret.trim_end_matches('=').as_bytes()).ok()
}

/// HOTP value for `counter` (RFC 4226 dynamic truncation).
pub fn hotp(key: &[u8], counter: u64, digits: u32, algorithm: Algorithm) -> String {
    fn mac<D: hmac::EagerHash>(key: &[u8], msg: &[u8]) -> Vec<u8>
    where
        Hmac<D>: KeyInit + Mac,
    {
        let mut mac = <Hmac<D> as KeyInit>::new_from_slice(key).expect("HMAC takes any key length");
        mac.update(msg);
        mac.finalize().into_bytes().to_vec()
    }
    let msg = counter.to_be_bytes();
    let digest = match algorithm {
        Algorithm::Sha1 => mac::<sha1::Sha1>(key, &msg),
        Algorithm::Sha256 => mac::<sha2::Sha256>(key, &msg),
        Algorithm::Sha512 => mac::<sha2::Sha512>(key, &msg),
    };
    let offset = (digest[digest.len() - 1] & 0x0f) as usize;
    let binary = u32::from_be_bytes([
        digest[offset] & 0x7f,
        digest[offset + 1],
        digest[offset + 2],
        digest[offset + 3],
    ]);
    let digits = digits.clamp(6, 9);
    let value = binary % 10u32.pow(digits);
    format!("{value:0width$}", width = digits as usize)
}

/// TOTP value at Unix time `now`.
pub fn totp(key: &[u8], now: u64, period: u32, digits: u32, algorithm: Algorithm) -> String {
    hotp(key, now / u64::from(period.max(1)), digits, algorithm)
}

/// Seconds until the code for `period` changes.
pub fn seconds_left(now: u64, period: u32) -> u32 {
    let period = u64::from(period.max(1));
    (period - now % period) as u32
}

#[cfg(test)]
mod tests {
    use super::*;

    // RFC 6238 appendix B: the seed is "12345678901234567890" repeated to
    // the hash's key length.
    const SEED20: &[u8] = b"12345678901234567890";
    const SEED32: &[u8] = b"12345678901234567890123456789012";
    const SEED64: &[u8] = b"1234567890123456789012345678901234567890123456789012345678901234";

    #[test]
    fn rfc6238_vectors() {
        let cases: [(u64, &str, &str, &str); 6] = [
            (59, "94287082", "46119246", "90693936"),
            (1111111109, "07081804", "68084774", "25091201"),
            (1111111111, "14050471", "67062674", "99943326"),
            (1234567890, "89005924", "91819424", "93441116"),
            (2000000000, "69279037", "90698825", "38618901"),
            (20000000000, "65353130", "77737706", "47863826"),
        ];
        for (time, sha1, sha256, sha512) in cases {
            assert_eq!(totp(SEED20, time, 30, 8, Algorithm::Sha1), sha1, "sha1 @ {time}");
            assert_eq!(totp(SEED32, time, 30, 8, Algorithm::Sha256), sha256, "sha256 @ {time}");
            assert_eq!(totp(SEED64, time, 30, 8, Algorithm::Sha512), sha512, "sha512 @ {time}");
        }
    }

    #[test]
    fn rfc4226_hotp_vectors() {
        let expected = ["755224", "287082", "359152", "969429", "338314"];
        for (counter, code) in expected.iter().enumerate() {
            assert_eq!(hotp(SEED20, counter as u64, 6, Algorithm::Sha1), *code);
        }
    }

    #[test]
    fn secrets_are_normalized_or_explained() {
        assert_eq!(normalize_secret("jbsw y3dp-ehpk 3pxp").unwrap(), "JBSWY3DPEHPK3PXP");
        assert_eq!(normalize_secret("JBSWY3DPEHPK3PXP====").unwrap(), "JBSWY3DPEHPK3PXP");
        assert!(normalize_secret("JBSWY3DPEHPK3PX1").unwrap_err().contains("'1'"));
        assert!(normalize_secret("").is_err());
        assert!(normalize_secret("ABCDEFGH").unwrap_err().contains("too short"));
    }

    #[test]
    fn countdown() {
        assert_eq!(seconds_left(0, 30), 30);
        assert_eq!(seconds_left(29, 30), 1);
        assert_eq!(seconds_left(30, 30), 30);
    }
}
