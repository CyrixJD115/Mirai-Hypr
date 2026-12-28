//! The kernel's own list of sockets (sock_diag), with the bytes each TCP
//! connection has carried. It needs no special rights.
use std::{
    collections::{HashMap, HashSet},
    fs, io, mem,
    net::{IpAddr, Ipv4Addr, Ipv6Addr},
    os::fd::{AsRawFd, FromRawFd, OwnedFd},
};

#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug)]
pub enum Proto {
    Tcp,
    Udp,
}
#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug)]
pub struct Key {
    pub proto: Proto,
    pub local: (IpAddr, u16),
    pub remote: (IpAddr, u16),
}
#[derive(Clone, Debug)]
pub struct Socket {
    pub key: Key,
    pub state: u8,
    pub uid: u32,
    pub inode: u32,
    /// Bytes received and acknowledged. UDP does not count them.
    pub bytes: Option<(u64, u64)>,
    /// Round trip and the best one yet, in milliseconds.
    pub rtt: Option<(f64, f64)>,
    pub retrans: u32,
}
pub const ESTABLISHED: u8 = 1;
pub const CLOSE: u8 = 7;
pub const LISTEN: u8 = 10;

fn addr(family: u8, raw: &[u8]) -> IpAddr {
    if family == libc::AF_INET as u8 {
        Ipv4Addr::new(raw[0], raw[1], raw[2], raw[3]).into()
    } else {
        let b: [u8; 16] = raw[..16].try_into().unwrap();
        Ipv6Addr::from(b).to_canonical()
    }
}
fn u32_at(b: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_ne_bytes(b.get(at..at + 4)?.try_into().ok()?))
}
fn u64_at(b: &[u8], at: usize) -> Option<u64> {
    Some(u64::from_ne_bytes(b.get(at..at + 8)?.try_into().ok()?))
}

fn ask(fd: &OwnedFd, family: u8, proto: Proto, states: u32, out: &mut Vec<Socket>) -> io::Result<()> {
    let mut req = [0u8; 72];
    req[0..4].copy_from_slice(&72u32.to_ne_bytes());
    req[4..6].copy_from_slice(&20u16.to_ne_bytes()); // SOCK_DIAG_BY_FAMILY
    req[6..8].copy_from_slice(&((libc::NLM_F_REQUEST | libc::NLM_F_DUMP) as u16).to_ne_bytes());
    req[16] = family;
    req[17] = if proto == Proto::Tcp { libc::IPPROTO_TCP } else { libc::IPPROTO_UDP } as u8;
    req[18] = 1 << 1; // INET_DIAG_INFO
    req[20..24].copy_from_slice(&states.to_ne_bytes());
    // SAFETY: the buffer outlives the call and its length is given.
    if unsafe { libc::send(fd.as_raw_fd(), req.as_ptr().cast(), req.len(), 0) } < 0 {
        return Err(io::Error::last_os_error());
    }
    let mut buf = vec![0u8; 1 << 16];
    loop {
        // SAFETY: as above.
        let n = unsafe { libc::recv(fd.as_raw_fd(), buf.as_mut_ptr().cast(), buf.len(), 0) };
        if n <= 0 {
            return Err(io::Error::last_os_error());
        }
        let mut rest = &buf[..n as usize];
        while rest.len() >= 16 {
            let len = u32_at(rest, 0).unwrap() as usize;
            let kind = u16::from_ne_bytes([rest[4], rest[5]]);
            if len < 16 || len > rest.len() {
                return Ok(());
            }
            match i32::from(kind) {
                libc::NLMSG_DONE => return Ok(()),
                libc::NLMSG_ERROR => return Err(io::Error::other("sock_diag refused")),
                _ => out.extend(parse(&rest[16..len], proto)),
            }
            rest = &rest[((len + 3) & !3).min(rest.len())..];
        }
    }
}
fn parse(m: &[u8], proto: Proto) -> Option<Socket> {
    if m.len() < 72 {
        return None;
    }
    let family = m[0];
    let port = |at: usize| u16::from_be_bytes([m[at], m[at + 1]]);
    let mut s = Socket {
        key: Key { proto, local: (addr(family, &m[8..24]), port(4)), remote: (addr(family, &m[24..40]), port(6)) },
        state: m[1],
        uid: u32_at(m, 64)?,
        inode: u32_at(m, 68)?,
        bytes: None,
        rtt: None,
        retrans: 0,
    };
    let mut rest = &m[72..];
    while rest.len() >= 4 {
        let (len, kind) = (u16::from_ne_bytes([rest[0], rest[1]]) as usize, u16::from_ne_bytes([rest[2], rest[3]]));
        if len < 4 || len > rest.len() {
            break;
        }
        if kind == 2 && proto == Proto::Tcp {
            let i = &rest[4..len]; // struct tcp_info
            s.bytes = u64_at(i, 128).zip(u64_at(i, 120));
            let ms = |at| u32_at(i, at).map(|v| f64::from(v) / 1000.);
            // The kernel says 0xffffffff before it has measured one.
            s.rtt = ms(68).filter(|v| *v > 0.).map(|now| (now, ms(148).filter(|v| *v > 0. && *v < 4e6).unwrap_or(now)));
            s.retrans = u32_at(i, 100).unwrap_or(0);
        }
        rest = &rest[((len + 3) & !3).min(rest.len())..];
    }
    Some(s)
}

/// Every TCP and UDP socket there is.
pub fn sockets() -> io::Result<Vec<Socket>> {
    // SAFETY: a new descriptor that nobody else owns.
    let fd = unsafe {
        let fd = libc::socket(libc::AF_NETLINK, libc::SOCK_DGRAM | libc::SOCK_CLOEXEC, 4); // NETLINK_SOCK_DIAG
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        OwnedFd::from_raw_fd(fd)
    };
    let wait = libc::timeval { tv_sec: 2, tv_usec: 0 };
    // SAFETY: the option's value has the size that is given.
    unsafe {
        libc::setsockopt(fd.as_raw_fd(), libc::SOL_SOCKET, libc::SO_RCVTIMEO, (&raw const wait).cast(), mem::size_of_val(&wait) as u32);
    }
    let mut out = Vec::new();
    for family in [libc::AF_INET as u8, libc::AF_INET6 as u8] {
        ask(&fd, family, Proto::Tcp, 1 << ESTABLISHED | 1 << 2 | 1 << 3 | 1 << LISTEN, &mut out)?;
        ask(&fd, family, Proto::Udp, 1 << ESTABLISHED | 1 << CLOSE, &mut out)?;
    }
    Ok(out)
}

/// Which program holds a socket. Only one's own programs can be asked.
#[derive(Default)]
pub struct Owners {
    known: HashMap<u32, (u32, String)>,
    unknown: HashSet<u32>,
    looked: f64,
}
impl Owners {
    pub fn update(&mut self, sockets: &[Socket]) {
        let live: HashSet<u32> = sockets.iter().map(|s| s.inode).filter(|i| *i != 0).collect();
        self.known.retain(|i, _| live.contains(i));
        self.unknown.retain(|i| live.contains(i));
        let fresh = live.iter().any(|i| !self.known.contains_key(i) && !self.unknown.contains(i));
        // Looking through every program is the dear part: only for new sockets.
        if !fresh || crate::now() - self.looked < 0.9 {
            return;
        }
        self.looked = crate::now();
        for p in fs::read_dir("/proc").into_iter().flatten().flatten() {
            let Some(pid) = p.file_name().to_str().and_then(|s| s.parse::<u32>().ok()) else { continue };
            let Ok(fds) = fs::read_dir(p.path().join("fd")) else { continue };
            let mut name = None;
            for fd in fds.flatten() {
                let Ok(to) = fs::read_link(fd.path()) else { continue };
                let Some(inode) = to.to_str().and_then(|s| s.strip_prefix("socket:[")?.strip_suffix(']')?.parse().ok()) else { continue };
                if live.contains(&inode) && !self.known.contains_key(&inode) {
                    let name = name.get_or_insert_with(|| program(pid));
                    self.known.insert(inode, (pid, name.clone()));
                }
            }
        }
        self.unknown = live.into_iter().filter(|i| !self.known.contains_key(i)).collect();
    }
    pub fn of(&self, inode: u32) -> Option<&(u32, String)> {
        self.known.get(&inode)
    }
}
/// What people call it: a script goes by its own name, not by its interpreter's.
fn program(pid: u32) -> String {
    let args = fs::read(format!("/proc/{pid}/cmdline")).unwrap_or_default();
    let mut args = args.split(|b| *b == 0).filter(|a| !a.is_empty()).map(String::from_utf8_lossy);
    let base = |s: &str| s.rsplit('/').next().unwrap_or(s).to_owned();
    let first = args.next().map(|a| base(a.split(' ').next().unwrap_or(&a))).unwrap_or_default();
    let comm = fs::read_to_string(format!("/proc/{pid}/comm")).unwrap_or_default().trim().to_owned();
    if ["python", "node", "ruby", "perl", "bash", "sh", "java", "electron", "bun", "deno"].iter().any(|i| first.trim_end_matches(|c: char| c.is_ascii_digit() || c == '.') == *i)
        // After -c or -e comes a program's text, not its name.
        && let Some(script) = args.find(|a| !a.starts_with('-') || matches!(&a[..], "-c" | "-e"))
        && !script.starts_with('-')
    {
        let name = base(&script);
        let name = name.split_once('.').map_or(name.as_str(), |n| n.0);
        if !name.is_empty() {
            return name.to_owned();
        }
    }
    if comm.is_empty() { first } else { comm }
}

/// Bytes in and out of the wires and radios. What runs through a tunnel or a
/// bridge passes one of these as well and would count twice.
pub fn wires() -> (u64, u64) {
    let text = fs::read_to_string("/proc/net/dev").unwrap_or_default();
    let mut sum = (0, 0);
    for line in text.lines().skip(2) {
        let Some((name, rest)) = line.split_once(':') else { continue };
        if !fs::exists(format!("/sys/class/net/{}/device", name.trim())).unwrap_or(false) {
            continue;
        }
        let v: Vec<u64> = rest.split_whitespace().filter_map(|v| v.parse().ok()).collect();
        if v.len() > 8 {
            sum = (sum.0 + v[0], sum.1 + v[8]);
        }
    }
    sum
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{io::{Read, Write}, net::{TcpListener, TcpStream}};

    #[test]
    fn the_kernel_counts_real_bytes_and_names_the_program() {
        let l = TcpListener::bind("127.0.0.1:0").unwrap();
        let mut a = TcpStream::connect(l.local_addr().unwrap()).unwrap();
        let (mut b, _) = l.accept().unwrap();
        a.write_all(&[7; 5000]).unwrap();
        b.read_exact(&mut [0; 5000]).unwrap();
        let all = sockets().unwrap();
        let port = l.local_addr().unwrap().port();
        assert!(all.iter().any(|s| s.state == LISTEN && s.key.local.1 == port));
        let from = all.iter().find(|s| s.key.local.1 == a.local_addr().unwrap().port() && s.key.remote.1 == port).unwrap();
        // The greeting (SYN) counts as one.
        assert!((5000..=5001).contains(&from.bytes.unwrap().1));
        assert!(from.rtt.is_some());
        let mut owners = Owners::default();
        owners.update(&all);
        assert_eq!(owners.of(from.inode).unwrap().0, std::process::id());
    }
}
