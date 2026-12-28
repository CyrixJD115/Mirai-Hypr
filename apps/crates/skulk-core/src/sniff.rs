//! skulk-sniff: the only part of Skulk that sees packets, and the only one
//! with a special right (cap_net_raw). It counts what UDP carries for each
//! address, and reads the names in DNS answers and in the greeting of TLS.
//! It keeps no contents, writes no files and opens no connection; its output
//! has one line of JSON each second. It ends when its input is closed.
use std::{
    collections::{HashMap, HashSet},
    io::{self, Read, Write},
    mem,
    net::IpAddr,
    os::fd::{AsRawFd, FromRawFd, OwnedFd},
    time::{Duration, Instant},
};

#[derive(Default)]
struct Count {
    udp: HashMap<(IpAddr, u16), (u64, u64)>,
    names: HashSet<(IpAddr, String)>,
}
fn be16(b: &[u8], at: usize) -> Option<usize> {
    Some(usize::from(u16::from_be_bytes([*b.get(at)?, *b.get(at + 1)?])))
}
/// Only what can stand in a name: these lines go on to other programs.
fn clean(name: &str) -> Option<String> {
    (name.len() > 3 && name.len() < 254 && name.contains('.') && name.bytes().all(|c| c.is_ascii_alphanumeric() || b"-_.".contains(&c))).then(|| name.to_lowercase())
}

impl Count {
    /// One packet, from its IP header on; `len` is its true length.
    fn packet(&mut self, p: &[u8], len: u64, out: bool) -> Option<()> {
        let (proto, from, to, body): (u8, IpAddr, IpAddr, &[u8]) = match p.first()? >> 4 {
            4 => {
                let head = usize::from(p[0] & 15) * 4;
                if be16(p, 6)? & 0x1fff != 0 {
                    return None; // a later piece of a packet has no ports
                }
                let a = |i: usize| p.get(i..i + 4).and_then(|b| <[u8; 4]>::try_from(b).ok()).map(IpAddr::from);
                (*p.get(9)?, a(12)?, a(16)?, p.get(head..)?)
            }
            6 => {
                let a = |i: usize| p.get(i..i + 16).and_then(|b| <[u8; 16]>::try_from(b).ok()).map(IpAddr::from);
                (*p.get(6)?, a(8)?, a(24)?, p.get(40..)?)
            }
            _ => return None,
        };
        if from.is_loopback() || from.is_multicast() || to.is_multicast() {
            return None;
        }
        let (sport, dport) = (be16(body, 0)?, be16(body, 2)?);
        if proto == 17 {
            let (ip, port) = if out { (to, dport) } else { (from, sport) };
            let c = self.udp.entry((ip, port as u16)).or_default();
            *(if out { &mut c.1 } else { &mut c.0 }) += len;
            if sport == 53 && !out {
                self.dns(body.get(8..)?);
            }
        } else if proto == 6 && out {
            let data = body.get(usize::from(body.get(12)? >> 4) * 4..)?;
            if let Some(name) = hello(data).and_then(clean) {
                self.names.insert((to, name));
            }
        }
        Some(())
    }
    /// The name that was asked for, and the addresses in the answer.
    fn dns(&mut self, d: &[u8]) -> Option<()> {
        if d.get(2)? & 0x80 == 0 || be16(d, 4)? != 1 {
            return None;
        }
        let (mut at, mut name) = (12, String::new());
        loop {
            let n = usize::from(*d.get(at)?);
            at += 1;
            if n == 0 { break }
            if n > 63 { return None }
            if !name.is_empty() { name.push('.') }
            name.push_str(std::str::from_utf8(d.get(at..at + n)?).ok()?);
            at += n;
        }
        at += 4;
        let name = clean(&name)?;
        for _ in 0..be16(d, 6)?.min(40) {
            loop {
                let n = usize::from(*d.get(at)?);
                if n >= 0xc0 { at += 2; break }
                at += n + 1;
                if n == 0 { break }
            }
            let (kind, size) = (be16(d, at)?, be16(d, at + 8)?);
            let data = d.get(at + 10..at + 10 + size)?;
            let ip = <[u8; 4]>::try_from(data).map(IpAddr::from).or_else(|_| <[u8; 16]>::try_from(data).map(IpAddr::from));
            if let (1 | 28, Ok(ip)) = (kind, ip) {
                self.names.insert((ip, name.clone()));
            }
            at += 10 + size;
        }
        Some(())
    }
    fn line(&mut self) -> String {
        let udp: Vec<_> = self.udp.drain().map(|((ip, port), (down, up))| serde_json::json!([ip, port, down, up])).collect();
        let names: Vec<_> = self.names.drain().collect();
        serde_json::json!({"udp": udp, "names": names}).to_string()
    }
}
/// The server's name in a TLS ClientHello.
fn hello(d: &[u8]) -> Option<&str> {
    if d.first()? != &22 || d.get(5)? != &1 {
        return None;
    }
    let mut at = 5 + 4 + 2 + 32;
    at += 1 + usize::from(*d.get(at)?);
    at += 2 + be16(d, at)?;
    at += 1 + usize::from(*d.get(at)?);
    let end = at + 2 + be16(d, at)?;
    at += 2;
    while at + 4 <= end {
        let (kind, size) = (be16(d, at)?, be16(d, at + 2)?);
        if kind == 0 {
            let n = be16(d, at + 7)?;
            return std::str::from_utf8(d.get(at + 9..at + 9 + n)?).ok();
        }
        at += 4 + size;
    }
    None
}

fn main() -> io::Result<()> {
    // SAFETY: a new descriptor that nobody else owns; every pointer below
    // points at a local that has the size given with it.
    let fd = unsafe {
        let fd = libc::socket(libc::AF_PACKET, libc::SOCK_DGRAM | libc::SOCK_CLOEXEC, i32::from((libc::ETH_P_ALL as u16).to_be()));
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        let wait = libc::timeval { tv_sec: 0, tv_usec: 250_000 };
        libc::setsockopt(fd, libc::SOL_SOCKET, libc::SO_RCVTIMEO, (&raw const wait).cast(), size_of_val(&wait) as u32);
        OwnedFd::from_raw_fd(fd)
    };
    println!("{{\"ready\":true}}");
    io::stdout().flush()?;
    std::thread::spawn(|| {
        let _ = io::stdin().read_to_end(&mut Vec::new());
        std::process::exit(0);
    });
    let (mut c, mut told) = (Count::default(), Instant::now());
    // Enough for headers, a DNS answer and a greeting; the rest is cut off.
    let mut buf = [0u8; 1600];
    loop {
        // SAFETY: as above.
        let (n, at) = unsafe {
            let mut at = mem::zeroed::<libc::sockaddr_ll>();
            let mut len = size_of_val(&at) as u32;
            let n = libc::recvfrom(fd.as_raw_fd(), buf.as_mut_ptr().cast(), buf.len(), libc::MSG_TRUNC, (&raw mut at).cast(), &raw mut len);
            (n, at)
        };
        if n > 0 && matches!(i32::from(u16::from_be(at.sll_protocol)), libc::ETH_P_IP | libc::ETH_P_IPV6) {
            c.packet(&buf[..(n as usize).min(buf.len())], n as u64, at.sll_pkttype == libc::PACKET_OUTGOING);
        }
        if told.elapsed() >= Duration::from_secs(1) {
            told = Instant::now();
            println!("{}", c.line());
            io::stdout().flush()?;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn ip4(proto: u8, body: &[u8]) -> Vec<u8> {
        let mut p = vec![0x45, 0, 0, 0, 0, 0, 0, 0, 64, proto, 0, 0, 10, 0, 0, 1, 9, 9, 9, 9];
        p.extend(body);
        p
    }
    #[test]
    fn counts_udp_by_the_far_end() {
        let mut c = Count::default();
        c.packet(&ip4(17, &[0x9c, 0x40, 1, 0xbb, 0, 8, 0, 0]), 1200, true);
        c.packet(&ip4(17, &[0x9c, 0x40, 1, 0xbb, 0, 8, 0, 0]), 300, true);
        assert_eq!(c.udp[&("9.9.9.9".parse().unwrap(), 443)], (0, 1500));
    }
    #[test]
    fn reads_names_and_survives_rubbish() {
        let mut dns = vec![0, 1, 0x81, 0x80, 0, 1, 0, 1, 0, 0, 0, 0, 3, b'd', b'e', b'n', 7];
        dns.extend(b"example\0\0\x01\0\x01\xc0\x0c\0\x01\0\x01\0\0\0\x3c\0\x04\xcb\0\x71\x09");
        let mut c = Count::default();
        c.dns(&dns);
        assert!(c.names.contains(&("203.0.113.9".parse().unwrap(), "den.example".into())));
        let mut h = vec![22, 3, 1, 0, 0, 1, 0, 0, 0, 3, 3];
        h.extend([0; 32]);
        h.extend([0, 0, 2, 0x13, 1, 1, 0]);
        h.extend([0, 20, 0, 0, 0, 16, 0, 14, 0, 0, 11]);
        h.extend(b"den.example");
        assert_eq!(hello(&h), Some("den.example"));
        for n in 0..h.len() {
            let _ = hello(&h[..n]);
        }
        for n in 0..dns.len() {
            let _ = Count::default().dns(&dns[..n]);
            let _ = c.packet(&ip4(6, &h[..n.min(h.len())]), 9, true);
        }
        assert!(clean("a\"b.example").is_none());
    }
}
