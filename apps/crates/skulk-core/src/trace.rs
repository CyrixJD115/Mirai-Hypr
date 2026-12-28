//! The way a packet takes. Pings go out that die after one hop, two hops, …
//! and each router on the way says that it dropped one. Linux lets every user
//! do this with "ping sockets", so it needs no special rights.
use std::{
    io, mem,
    net::IpAddr,
    os::fd::{AsRawFd, FromRawFd, OwnedFd},
    time::{Duration, Instant},
};

#[derive(Clone, Debug)]
pub struct Hop {
    pub ttl: u8,
    pub ip: Option<IpAddr>,
    pub ms: f64,
}
const HOPS: u8 = 30;
const TRIES: usize = 3;

struct Probe {
    fd: OwnedFd,
    ttl: u8,
    sent: Instant,
}
fn check(r: i32) -> io::Result<i32> {
    if r < 0 { Err(io::Error::last_os_error()) } else { Ok(r) }
}
fn probe(to: IpAddr, ttl: u8) -> io::Result<Probe> {
    let six = to.is_ipv6();
    // SAFETY: a new descriptor; every pointer below points at a local of the given size.
    unsafe {
        let (family, proto) = if six { (libc::AF_INET6, libc::IPPROTO_ICMPV6) } else { (libc::AF_INET, libc::IPPROTO_ICMP) };
        let fd = OwnedFd::from_raw_fd(check(libc::socket(family, libc::SOCK_DGRAM | libc::SOCK_CLOEXEC | libc::SOCK_NONBLOCK, proto))?);
        let set = |level, name, v: i32| check(libc::setsockopt(fd.as_raw_fd(), level, name, (&raw const v).cast(), 4));
        let mut msg = [0u8; 32];
        let (mut a4, mut a6) = (mem::zeroed::<libc::sockaddr_in>(), mem::zeroed::<libc::sockaddr_in6>());
        let (at, len): (*const libc::sockaddr, usize) = match to {
            IpAddr::V4(a) => {
                set(libc::IPPROTO_IP, libc::IP_TTL, ttl.into())?;
                set(libc::IPPROTO_IP, libc::IP_RECVERR, 1)?;
                msg[0] = 8;
                a4.sin_family = libc::AF_INET as u16;
                a4.sin_addr.s_addr = u32::from_ne_bytes(a.octets());
                ((&raw const a4).cast(), size_of_val(&a4))
            }
            IpAddr::V6(a) => {
                set(libc::IPPROTO_IPV6, libc::IPV6_UNICAST_HOPS, ttl.into())?;
                set(libc::IPPROTO_IPV6, libc::IPV6_RECVERR, 1)?;
                msg[0] = 128;
                a6.sin6_family = libc::AF_INET6 as u16;
                a6.sin6_addr.s6_addr = a.octets();
                ((&raw const a6).cast(), size_of_val(&a6))
            }
        };
        msg[7] = ttl;
        let sent = Instant::now();
        if libc::sendto(fd.as_raw_fd(), msg.as_ptr().cast(), msg.len(), 0, at, len as u32) < 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(Probe { fd, ttl, sent })
    }
}
/// Who complained, or None if the goal itself answered.
fn read(p: &Probe) -> Option<Option<IpAddr>> {
    // SAFETY: the buffers outlive the call; every read of the control data is
    // unaligned and lies inside the message that the kernel described.
    unsafe {
        let (mut data, mut control) = ([0u8; 256], [0u64; 64]);
        let mut iov = libc::iovec { iov_base: data.as_mut_ptr().cast(), iov_len: data.len() };
        let mut m = mem::zeroed::<libc::msghdr>();
        m.msg_iov = &raw mut iov;
        m.msg_iovlen = 1;
        m.msg_control = control.as_mut_ptr().cast();
        m.msg_controllen = size_of_val(&control);
        if libc::recvmsg(p.fd.as_raw_fd(), &raw mut m, libc::MSG_ERRQUEUE) >= 0 {
            let mut c = libc::CMSG_FIRSTHDR(&raw const m);
            while !c.is_null() {
                let body = libc::CMSG_DATA(c);
                let room = (*c).cmsg_len as usize - libc::CMSG_LEN(0) as usize;
                let err = size_of::<libc::sock_extended_err>();
                match ((*c).cmsg_level, (*c).cmsg_type) {
                    (libc::IPPROTO_IP, libc::IP_RECVERR) if room >= err + 16 => {
                        let a: libc::sockaddr_in = body.add(err).cast::<libc::sockaddr_in>().read_unaligned();
                        return Some(Some(IpAddr::from(a.sin_addr.s_addr.to_ne_bytes()))).filter(|a| *a != Some(IpAddr::from([0; 4])));
                    }
                    (libc::IPPROTO_IPV6, libc::IPV6_RECVERR) if room >= err + 28 => {
                        let a: libc::sockaddr_in6 = body.add(err).cast::<libc::sockaddr_in6>().read_unaligned();
                        return Some(Some(IpAddr::from(a.sin6_addr.s6_addr))).filter(|a| *a != Some(IpAddr::from([0; 16])));
                    }
                    _ => {}
                }
                c = libc::CMSG_NXTHDR(&raw const m, c);
            }
            return None;
        }
        (libc::recv(p.fd.as_raw_fd(), data.as_mut_ptr().cast(), data.len(), 0) > 0).then_some(None)
    }
}

/// Every hop at once, so a whole way takes about two seconds.
pub fn trace(to: IpAddr) -> io::Result<Vec<Hop>> {
    let mut hops: Vec<Hop> = (1..=HOPS).map(|ttl| Hop { ttl, ip: None, ms: 0. }).collect();
    let mut goal = HOPS;
    let mut probes = Vec::new();
    for _ in 0..TRIES {
        for ttl in 1..=HOPS {
            probes.push(probe(to, ttl)?);
            std::thread::sleep(Duration::from_micros(700)); // routers answer only so many at once
        }
    }
    let end = Instant::now() + Duration::from_millis(2200);
    while !probes.is_empty() && Instant::now() < end {
        let mut fds: Vec<libc::pollfd> = probes.iter().map(|p| libc::pollfd { fd: p.fd.as_raw_fd(), events: libc::POLLIN, revents: 0 }).collect();
        let left = end.saturating_duration_since(Instant::now()).as_millis() as i32;
        // SAFETY: the list and its length belong together.
        if unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, left.max(1)) } <= 0 {
            break;
        }
        let mut i = 0;
        probes.retain(|p| {
            i += 1;
            if fds[i - 1].revents == 0 {
                return true;
            }
            let ms = p.sent.elapsed().as_secs_f64() * 1000.;
            if let Some(from) = read(p) {
                let h = &mut hops[p.ttl as usize - 1];
                if from.is_none() {
                    goal = goal.min(p.ttl);
                }
                if h.ip.is_none() || ms < h.ms {
                    (h.ip, h.ms) = (Some(from.unwrap_or(to)), ms);
                }
            }
            false
        });
    }
    hops.truncate(goal as usize);
    while hops.last().is_some_and(|h| h.ip.is_none()) {
        hops.pop();
    }
    Ok(hops)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn this_computer_is_one_hop_away() {
        // Where the kernel forbids ping sockets there is nothing to test.
        let Ok(way) = trace("127.0.0.1".parse().unwrap()) else { return };
        assert_eq!(way.len(), 1);
        assert_eq!(way[0].ip, Some("127.0.0.1".parse().unwrap()));
        assert!(way[0].ms < 500.);
    }
}
