//! Window effects as they really are: small windows that open and close with
//! the very shader the Hyprland plugin runs, drawn beside everything else. What
//! they show and when is in den-core.

use crate::{Skin, mix};
use bytemuck::{Pod, Zeroable};
use den_core::film::{ROOM, shader as source, take};
use iced::widget::shader::{self, Viewport};
use iced::{Color, Element, Fill, Rectangle, mouse, wgpu};

pub use den_core::film::{COUNT, SURPRISE, Timing};

/// What the shader is told, and how.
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
#define looks kind.z
#define seen how.w
#define dstPos vec2(0.0)
vec2 spot(vec2 part) { return (gl_FragCoord.xy + part - place.xy) * place.z; }
";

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
        let t = take(self.open, self.close, self.time, self.timing);
        Shot {
            slot: self.slot,
            zoom: self.zoom,
            u: Uniform {
                place: [0.0; 4],
                window: [0.0; 4],
                accent: rgb(k.accent, self.glow),
                inside: rgb(mix(k.bg, k.line, 0.35), 1.0),
                words: rgb(k.dim, 1.0),
                how: [t.p, self.twist, t.seed, k.fg.a],
                kind: [t.style, i32::from(self.detail), if self.zoom > 1.6 { 2 } else { 1 }, 0],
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
            source: wgpu::ShaderSource::Glsl { shader: source(HEAD).into(), stage: wgpu::naga::ShaderStage::Fragment, defines: &[] },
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
        let (x, y) = (w * ROOM, h * ROOM);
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
        let source = source(HEAD);
        let module = Frontend::default()
            .parse(&Options::from(naga::ShaderStage::Fragment), &source)
            .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
        Validator::new(ValidationFlags::all(), Capabilities::empty())
            .validate(&module)
            .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
        let (_, shot) = module.types.iter().find(|(_, t)| t.name.as_deref() == Some("Shot")).unwrap();
        assert_eq!(shot.inner.size(module.to_ctx()) as usize, size_of::<Uniform>());
    }
}
