//! Window effects as they really are: small windows that open and close with
//! the very shader the Hyprland plugin runs, drawn beside everything else.

use crate::{Skin, mix};
use bytemuck::{Pod, Zeroable};
use iced::widget::shader::{self, Viewport};
use iced::{Color, Element, Fill, Rectangle, mouse, wgpu};

/// The plugin's source. Its shader is taken from there, so what is shown here
/// can never drift away from what windows do.
const PLUGIN: &str = include_str!("../../../../plugins/vortex/vortex_gl.cpp");

/// The effects by number, how many there are, and the one that picks another.
pub const COUNT: i32 = 14;
pub const SURPRISE: i32 = 6;

/// Ours goes around it: other inputs, a painted window instead of a texture,
/// and several looks at each pixel, because the window is shown smaller.
const HEAD: &str = "#version 450 core
layout(set = 0, binding = 0) uniform Shot {
    vec4 place;   // its corner on the screen, and how many of its pixels fit in one of ours
    vec4 box;     // the window, in its own pixels
    vec4 accent_; // and the glow
    vec4 inside;
    vec4 words;
    vec4 how;     // progress, twist, seed, opacity
    ivec4 kind;   // style, fine detail, looks at each pixel, either way
};
layout(location = 0) out vec4 result;
#define p how.x
#define twist how.y
#define seed how.z
#define glow accent_.w
#define accent accent_.rgb
#define style kind.x
#define fringe (kind.y != 0)
#define dstPos vec2(0.0)
vec2 coord;
vec4 fragColor;
float bar(vec2 q, vec2 at, vec2 size) {
    vec2 d = step(at, q) * step(q, at + size);
    return d.x * d.y;
}
vec4 pick(vec2 px) {
    vec2  q = px - box.xy;
    vec2  e = abs(q - box.zw * 0.5) - box.zw * 0.5 + 14.0;
    float d = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - 14.0;
    if (d > 0.0) return vec4(0.0);
    vec3  c = inside.rgb * (0.86 + 0.2 * q.y / box.w);
    // A title, a list on the left, and lines of text.
    c = mix(c, words.rgb, bar(q, vec2(20.0, 18.0), vec2(box.z * 0.3, 6.0)));
    c = mix(c, accent, bar(q, vec2(box.z - 32.0, 16.0), vec2(12.0, 10.0)) * 0.9);
    c = mix(c, words.rgb, bar(q, vec2(0.0, 42.0), vec2(box.z, 2.0)) * 0.35);
    c = mix(c, words.rgb, bar(q, vec2(box.z * 0.27, 42.0), vec2(2.0, box.w)) * 0.35);
    float row = floor((q.y - 60.0) / 22.0);
    float y = q.y - 60.0 - row * 22.0;
    if (row >= 0.0 && y < 8.0 && q.y < box.w - 18.0) {
        float far = fract(sin(row * 12.9 + 4.1) * 43758.5);
        c = mix(c, words.rgb, bar(vec2(q.x, y), vec2(20.0, 0.0), vec2(box.z * (0.09 + 0.09 * far), 8.0)) * 0.55);
        float hot = row == 1.0 ? 1.0 : 0.0;
        c = mix(c, mix(words.rgb, accent, hot), bar(vec2(q.x, y), vec2(box.z * 0.33, 0.0), vec2(box.z * (0.25 + 0.34 * fract(far * 7.3)), 8.0)) * 0.8);
    }
    c = mix(c, accent, step(-3.0, d));
    return vec4(c, 1.0);
}
";
const TAIL: &str = "
void main() {
    int  n = max(kind.z, 1);
    vec4 sum = vec4(0.0);
    for (int i = 0; i < n * n; ++i) {
        vec2 part = (vec2(float(i % n), float(i / n)) + 0.5) / float(n) - 0.5;
        coord = (gl_FragCoord.xy + part - place.xy) * place.z;
        // Decode uses a signed distance to draw a one-pixel border. Its
        // canvas in the plugin ends at the window. Keep our padding clear.
        if (style == 9 && (any(lessThan(coord, box.xy)) || any(greaterThan(coord, box.xy + box.zw)))) continue;
        shade();
        sum += fragColor;
    }
    result = sum / float(n * n) * how.w;
}
";

fn source() -> String {
    let between = |text: &'static str, from: &str, to: &str| text.split_once(from).and_then(|(_, r)| r.split_once(to)).map(|(t, _)| t);
    let body = between(PLUGIN, "const char* FRAG = R\"(", ")\";")
        .and_then(|f| f.split_once("vec2 rot("))
        .expect("the plugin's shader begins as it did")
        .1;
    format!("{HEAD}vec2 rot({}{TAIL}", body.replace("void main()", "void shade()").replace("gl_FragCoord.xy", "coord"))
}

/// Times as they are set for the plugin.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Timing {
    pub open_ms: f32,
    pub close_ms: f32,
}

const BEFORE: f32 = 0.35;
const STAYS: f32 = 1.1;

impl Timing {
    pub fn still(self) -> f32 {
        BEFORE + self.open_ms * 0.00055
    }

    pub fn phase(self, time: f32) -> &'static str {
        let open = self.open_ms * 0.001;
        let local = time.rem_euclid(BEFORE + open + STAYS + self.close_ms * 0.001) - BEFORE;
        if local < 0.0 {
            "Ready"
        } else if local < open {
            "Opening"
        } else if local < open + STAYS {
            "Open"
        } else {
            "Closing"
        }
    }
}

/// Where the film is after `time` seconds: how much of the window is gone,
/// whether it is closing, and how often it has played.
pub fn at(style: i32, time: f32, t: Timing) -> (f32, bool, u32) {
    let (open, close) = (t.open_ms.max(1.0) / 1000.0, t.close_ms.max(1.0) / 1000.0);
    let whole = BEFORE + open + STAYS + close;
    let (round, now) = ((time / whole) as u32, time.rem_euclid(whole) - BEFORE);
    // As in the plugin's main.cpp: openingProgress and CVortexFadeout::render.
    if now < 0.0 {
        (1.0, false, round)
    } else if now < open + STAYS {
        let left = 1.0 - (now / open).min(1.0);
        (
            if style > SURPRISE {
                left
            } else if style > 0 {
                left * left
            } else {
                left.powi(3)
            },
            false,
            round,
        )
    } else {
        let gone = ((now - open - STAYS) / close).min(1.0);
        (if style > SURPRISE { gone } else { gone * gone * (3.0 - 2.0 * gone) }, true, round)
    }
}

/// Another effect each time, but the same for the same number.
fn surprise(round: u32) -> i32 {
    let i = (round.wrapping_mul(2_654_435_761) >> 16) as i32 % (COUNT - 1);
    if i < SURPRISE { i } else { i + 1 }
}

/// One small window. Every one in a view needs a `slot` of its own.
#[derive(Clone, Copy, Debug)]
pub struct Preview {
    pub slot: usize,
    pub open: i32,
    pub close: i32,
    pub time: f32,
    pub timing: Timing,
    pub twist: f32,
    pub glow: f32,
    pub skin: Skin,
    /// Also the light parts: particle nets, split colours.
    pub detail: bool,
    /// How much larger the window is than its picture.
    pub zoom: f32,
}

impl Preview {
    pub fn view<'a, M: 'a>(self, height: f32) -> Element<'a, M> {
        shader::Shader::new(self).width(Fill).height(height).into()
    }
}

#[repr(C)]
#[derive(Clone, Copy, Debug, Pod, Zeroable)]
struct Uniform {
    place: [f32; 4],
    window: [f32; 4],
    accent: [f32; 4],
    inside: [f32; 4],
    words: [f32; 4],
    how: [f32; 4],
    kind: [i32; 4],
}

#[derive(Clone, Copy, Debug)]
pub struct Shot {
    slot: usize,
    zoom: f32,
    u: Uniform,
}

impl<M> shader::Program<M> for Preview {
    type State = ();
    type Primitive = Shot;

    fn draw(&self, _: &(), _: mouse::Cursor, _: Rectangle) -> Shot {
        let k = self.skin;
        let rgb = |c: Color, w: f32| [c.r, c.g, c.b, w];
        let (mut p, closing, round) = at(self.open, self.time, self.timing);
        let mut style = if closing { self.close } else { self.open };
        if style == SURPRISE {
            style = surprise(round * 2 + u32::from(closing));
        }
        // The two may count differently; the closing one has the last word.
        if closing || style != self.open {
            p = at(style, self.time, self.timing).0;
        }
        let seed = ((round * 2 + u32::from(closing)) as f32 * 0.379).fract();
        Shot {
            slot: self.slot,
            zoom: self.zoom,
            u: Uniform {
                place: [0.0; 4],
                window: [0.0; 4],
                accent: rgb(k.accent, self.glow),
                inside: rgb(mix(k.bg, k.line, 0.35), 1.0),
                words: rgb(k.dim, 1.0),
                how: [p, self.twist, seed, k.fg.a],
                kind: [style, i32::from(self.detail), if self.zoom > 1.6 { 2 } else { 1 }, 0],
            },
        }
    }
}

pub struct Pipeline {
    pipeline: wgpu::RenderPipeline,
    slots: Vec<(wgpu::Buffer, wgpu::BindGroup)>,
}

impl shader::Pipeline for Pipeline {
    fn new(device: &wgpu::Device, _: &wgpu::Queue, format: wgpu::TextureFormat) -> Self {
        let whole = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("corner to corner"),
            source: wgpu::ShaderSource::Wgsl("@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> { return vec4<f32>(f32((i & 1u) << 2u) - 1.0, f32((i & 2u) << 1u) - 1.0, 0.0, 1.0); }".into()),
        });
        let effects = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("window effects"),
            source: wgpu::ShaderSource::Glsl { shader: source().into(), stage: wgpu::naga::ShaderStage::Fragment, defines: &[] },
        });
        let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("window effects"),
            layout: None,
            vertex: wgpu::VertexState {
                module: &whole,
                entry_point: Some("vs"),
                compilation_options: Default::default(),
                buffers: &[],
            },
            primitive: Default::default(),
            depth_stencil: None,
            multisample: Default::default(),
            fragment: Some(wgpu::FragmentState {
                module: &effects,
                entry_point: Some("main"),
                compilation_options: Default::default(),
                targets: &[Some(wgpu::ColorTargetState {
                    format,
                    blend: Some(wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                    write_mask: wgpu::ColorWrites::ALL,
                })],
            }),
            multiview: None,
            cache: None,
        });
        Self { pipeline, slots: vec![] }
    }
}

impl shader::Primitive for Shot {
    type Pipeline = Pipeline;

    fn prepare(&self, p: &mut Pipeline, device: &wgpu::Device, queue: &wgpu::Queue, bounds: &Rectangle, viewport: &Viewport) {
        while p.slots.len() <= self.slot {
            let buffer = device.create_buffer(&wgpu::BufferDescriptor {
                label: Some("window effect"),
                size: size_of::<Uniform>() as u64,
                usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
                mapped_at_creation: false,
            });
            let group = device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("window effect"),
                layout: &p.pipeline.get_bind_group_layout(0),
                entries: &[wgpu::BindGroupEntry { binding: 0, resource: buffer.as_entire_binding() }],
            });
            p.slots.push((buffer, group));
        }
        let scale = viewport.scale_factor();
        let mut u = self.u;
        // Its size does not depend on how fine the screen is.
        u.place = [bounds.x * scale, bounds.y * scale, self.zoom / scale, 0.0];
        let (w, h) = (bounds.width * self.zoom, bounds.height * self.zoom);
        // Room around it, for sparks and light.
        let (x, y) = (w * 0.09, h * 0.09);
        u.window = [x, y, w - 2.0 * x, h - 2.0 * y];
        queue.write_buffer(&p.slots[self.slot].0, 0, bytemuck::bytes_of(&u));
    }

    fn draw(&self, p: &Pipeline, pass: &mut wgpu::RenderPass<'_>) -> bool {
        let Some((_, group)) = p.slots.get(self.slot) else { return false };
        pass.set_pipeline(&p.pipeline);
        pass.set_bind_group(0, group, &[]);
        pass.draw(0..3, 0..1);
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_plugins_shader_works_here_too() {
        use naga::front::glsl::{Frontend, Options};
        use naga::valid::{Capabilities, ValidationFlags, Validator};
        let source = source();
        let module = Frontend::default()
            .parse(&Options::from(naga::ShaderStage::Fragment), &source)
            .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
        Validator::new(ValidationFlags::all(), Capabilities::empty())
            .validate(&module)
            .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
        let (_, shot) = module.types.iter().find(|(_, t)| t.name.as_deref() == Some("Shot")).unwrap();
        assert_eq!(shot.inner.size(module.to_ctx()) as usize, size_of::<Uniform>());
    }

    #[test]
    fn it_moves_like_the_plugin() {
        let main = include_str!("../../../../plugins/vortex/main.cpp");
        for same in [
            "return style > 6 ? remaining : style ? remaining * remaining : remaining * remaining * remaining;",
            "d.progress = m_reveal.style > 6 ? T : T * T * (3.F - 2.F * T);",
            "return R < 6 ? R : R + 1;",
        ] {
            assert!(main.contains(same), "main.cpp moves differently now; follow it here: {same}");
        }
        let t = Timing { open_ms: 640.0, close_ms: 420.0 };
        let whole = BEFORE + 0.64 + STAYS + 0.42;
        for style in [0, 3, 7] {
            assert_eq!(at(style, 0.1, t), (1.0, false, 0), "nothing yet");
            assert_eq!(at(style, BEFORE + 0.7, t), (0.0, false, 0), "all there");
            assert!(at(style, whole - 0.001, t).0 > 0.98 && at(style, whole - 0.001, t).1, "gone again");
            assert_eq!(at(style, whole * 3.0 + 0.1, t).2, 3);
        }
        assert!((at(7, BEFORE + 0.32, t).0 - 0.5).abs() < 0.01 && (at(1, BEFORE + 0.32, t).0 - 0.25).abs() < 0.01);
    }

    #[test]
    fn a_surprise_is_any_but_itself() {
        let all: std::collections::BTreeSet<i32> = (0..400).map(surprise).collect();
        assert_eq!(all.len() as i32, COUNT - 1);
        assert!(!all.contains(&SURPRISE) && all.iter().all(|s| (0..COUNT).contains(s)));
    }

    #[test]
    fn phase_follows_both_configured_durations() {
        let t = Timing { open_ms: 1200.0, close_ms: 250.0 };
        assert_eq!(t.phase(t.still()), "Opening");
        assert_eq!(t.phase(BEFORE + 1.21), "Open");
        assert_eq!(t.phase(BEFORE + 1.2 + STAYS + 0.24), "Closing");
        assert_eq!(t.phase(BEFORE + 1.2 + STAYS + 0.26), "Ready");
    }
}
