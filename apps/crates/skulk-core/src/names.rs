//! What an address calls itself: the name its owner gave it, asked from the
//! usual name server, or with deep capture the name a program really used.
//! Never read systemd-resolved's cache (`resolvectl show-cache`) here: it needs
//! an administrator, and asks for the password each time it is called.
use std::{
    collections::{HashMap, HashSet},
    ffi::CStr,
    mem,
    net::IpAddr,
    sync::Mutex,
};

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Debug)]
pub enum Source {
    Owner, // by reverse lookup
    Seen,  // read from the connection itself (deep capture)
}
#[derive(Default)]
struct Inner {
    known: HashMap<IpAddr, (String, Source)>,
    tried: HashSet<IpAddr>,
}
#[derive(Default)]
pub struct Names(Mutex<Inner>);

fn reverse(ip: IpAddr) -> Option<String> {
    let mut host = [0; 256];
    // SAFETY: each address structure is complete and passed with its own size;
    // the kernel's C library writes at most `host.len()` bytes and ends them.
    let bad = unsafe {
        let (mut a4, mut a6) = (mem::zeroed::<libc::sockaddr_in>(), mem::zeroed::<libc::sockaddr_in6>());
        let (at, len) = match ip {
            IpAddr::V4(a) => {
                a4.sin_family = libc::AF_INET as u16;
                a4.sin_addr.s_addr = u32::from_ne_bytes(a.octets());
                ((&raw const a4).cast(), size_of_val(&a4))
            }
            IpAddr::V6(a) => {
                a6.sin6_family = libc::AF_INET6 as u16;
                a6.sin6_addr.s6_addr = a.octets();
                ((&raw const a6).cast(), size_of_val(&a6))
            }
        };
        libc::getnameinfo(at, len as u32, host.as_mut_ptr(), host.len() as u32, std::ptr::null_mut(), 0, libc::NI_NAMEREQD)
    };
    // SAFETY: getnameinfo ended the text with a zero.
    (bad == 0).then(|| unsafe { CStr::from_ptr(host.as_ptr()) }.to_string_lossy().trim_end_matches('.').to_owned())
}

impl Names {
    pub fn get(&self, ip: IpAddr) -> Option<(String, Source)> {
        self.0.lock().unwrap().known.get(&ip).cloned()
    }
    pub fn learn(&self, ip: IpAddr, name: &str, source: Source) {
        let mut i = self.0.lock().unwrap();
        if name.is_empty() || i.known.get(&ip).is_some_and(|k| k.1 > source) {
            return;
        }
        i.known.insert(ip, (name.trim_end_matches('.').to_lowercase(), source));
    }
    /// Asks for the ones still without a name, each only once.
    pub fn look_up(&self, ips: &[IpAddr]) {
        for ip in ips {
            {
                let mut i = self.0.lock().unwrap();
                if i.known.contains_key(ip) || !i.tried.insert(*ip) {
                    continue;
                }
            }
            if let Some(name) = reverse(*ip) {
                self.learn(*ip, &name, Source::Owner);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn the_better_source_wins() {
        let n = Names::default();
        let ip = "203.0.113.9".parse().unwrap();
        n.learn(ip, "a.example", Source::Seen);
        n.learn(ip, "worse.example", Source::Owner);
        assert_eq!(n.get(ip).unwrap().0, "a.example");
        n.learn(ip, "Seen.example.", Source::Seen);
        assert_eq!(n.get(ip).unwrap().0, "seen.example");
    }
}
