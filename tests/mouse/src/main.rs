//! A mouse for the sandboxed tests: mouse click X Y | rclick X Y | mclick X Y | drag X Y X2 Y2 | hold X Y X2 Y2 (a drag that waits 2 s before letting go) | via X Y X2 Y2 X3 Y3 | scroll X Y N | hover X Y SECONDS
//! Positions are for a 1920x1080 screen.

use std::time::Duration;
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_pointer::{Axis, AxisSource, ButtonState}, wl_registry};
use wayland_client::{Connection, Dispatch, QueueHandle, delegate_noop};
use wayland_protocols_wlr::virtual_pointer::v1::client::{zwlr_virtual_pointer_manager_v1::ZwlrVirtualPointerManagerV1 as Manager, zwlr_virtual_pointer_v1::ZwlrVirtualPointerV1 as Pointer};

struct State;
impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for State {
    fn event(_: &mut Self, _: &wl_registry::WlRegistry, _: wl_registry::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}
delegate_noop!(State: Manager);
delegate_noop!(State: Pointer);

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let n: Vec<f64> = args[1..].iter().map(|a| a.parse()).collect::<Result<_, _>>()?;
    let c = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<State>(&c)?;
    let manager: Manager = globals.bind(&queue.handle(), 1..=2, ())?;
    let p = manager.create_virtual_pointer(None, &queue.handle(), ());
    let mut t = 0;
    let mut step = |f: &dyn Fn(u32)| -> Result<(), Box<dyn std::error::Error>> {
        t += 16;
        f(t);
        p.frame();
        queue.roundtrip(&mut State)?;
        std::thread::sleep(Duration::from_millis(16));
        Ok(())
    };
    let to = |t: u32, x: f64, y: f64| p.motion_absolute(t, x as u32, y as u32, 1920, 1080);
    for i in 0..4 {
        step(&|t| to(t, n[0] + f64::from(3 - i), n[1]))?;
    }
    std::thread::sleep(Duration::from_millis(120));
    match args[0].as_str() {
        "click" | "drag" | "hold" | "via" => {
            step(&|t| p.button(t, 272, ButtonState::Pressed))?;
            if args[0] != "click" {
                for i in 1..=20 {
                    let k = f64::from(i) / 20.0;
                    step(&|t| to(t, n[0] + (n[2] - n[0]) * k, n[1] + (n[3] - n[1]) * k))?;
                }
            }
            // Waits there, and goes on to a third place.
            if args[0] == "via" {
                // No hand is quite still, and only what moves is reported.
                for i in 0..14 {
                    std::thread::sleep(Duration::from_millis(84));
                    step(&|t| to(t, n[2] + f64::from(i % 2), n[3]))?;
                }
                for i in 1..=20 {
                    let k = f64::from(i) / 20.0;
                    step(&|t| to(t, n[2] + (n[4] - n[2]) * k, n[3] + (n[5] - n[3]) * k))?;
                }
                std::thread::sleep(Duration::from_millis(400));
            }
            if args[0] == "hold" {
                step(&|t| to(t, n[2] + 1.0, n[3]))?;
                std::thread::sleep(Duration::from_secs(2));
            }
            step(&|t| p.button(t, 272, ButtonState::Released))?;
        }
        "rclick" | "mclick" => {
            let button = if args[0] == "rclick" { 273 } else { 274 };
            step(&|t| p.button(t, button, ButtonState::Pressed))?;
            step(&|t| p.button(t, button, ButtonState::Released))?;
        }
        "scroll" => {
            // Fewer than none: upwards.
            let way = if n[2] < 0.0 { -1 } else { 1 };
            for _ in 0..n[2].abs() as i32 {
                step(&|t| {
                    p.axis_source(AxisSource::Wheel);
                    p.axis_discrete(t, Axis::VerticalScroll, 15.0 * f64::from(way), way);
                })?;
            }
        }
        // Stay there for some seconds.
        "hover" => std::thread::sleep(Duration::from_secs_f64(n[2])),
        _ => {}
    }
    std::thread::sleep(Duration::from_millis(60));
    Ok(())
}
