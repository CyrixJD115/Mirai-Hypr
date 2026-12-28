//! The living backdrop, drawn by the graphics chip in one pass.

use crate::Skin;
use bytemuck::{Pod, Zeroable};
use iced::widget::shader::{self, Viewport};
use iced::{Color, Element, Event, Fill, Point, Rectangle, mouse, wgpu, window};

/// Everything the scene needs to know for one frame.
#[derive(Clone, Debug)]
pub struct Scene {
    pub logo: String,
    pub time: f32,
    pub old: Skin,
    pub new: Skin,
    /// Where a theme change began and how far it has spread.
    pub wipe: (Point, f32),
    /// Brightness of its edge.
    pub edge: f32,
    pub orbit: Point,
    /// Radius of the orbit's core, and how visible all of it is.
    pub core: f32,
    pub strength: f32,
    /// How much of the ring is lit, 0 to 1.
    pub charge: f32,
    /// Extra glow while something happens, 0 to 1.
    pub energy: f32,
}

impl Scene {
    pub fn view<'a, M: 'a>(self) -> Element<'a, M> {
        shader::Shader::new(self).width(Fill).height(Fill).into()
    }
}

#[repr(C)]
#[derive(Clone, Copy, Debug, Pod, Zeroable)]
struct Look([[f32; 4]; 5]);

impl From<&Skin> for Look {
    fn from(k: &Skin) -> Self {
        let c = |c: Color| [c.r, c.g, c.b, 1.0];
        Self([c(k.ink), c(k.bg), c(k.accent), c(k.second), c(k.line)])
    }
}

#[repr(C)]
#[derive(Clone, Copy, Debug, Pod, Zeroable)]
struct Uniforms {
    view: [f32; 4],
    orbit: [f32; 4],
    pointer: [f32; 4],
    wipe: [f32; 4],
    icon_light: [f32; 4],
    old: Look,
    new: Look,
}

#[derive(Clone, Debug)]
pub struct Frame {
    values: Uniforms,
    logo: String,
}

/// The pointer, followed softly so that light trails behind it.
#[derive(Default)]
pub struct Trail {
    at: Option<Point>,
    seen: Option<iced::time::Instant>,
}

impl<M> shader::Program<M> for Scene {
    type State = Trail;
    type Primitive = Frame;

    fn update(&self, trail: &mut Trail, event: &Event, bounds: Rectangle, cursor: mouse::Cursor) -> Option<shader::Action<M>> {
        if let Event::Window(window::Event::RedrawRequested(now)) = event {
            let dt = trail.seen.map_or(0.0, |t| now.saturating_duration_since(t).as_secs_f32()).min(0.1);
            trail.seen = Some(*now);
            let to = cursor.position_in(bounds).unwrap_or(Point::new(-500.0, bounds.height * 0.5));
            let from = trail.at.unwrap_or(to);
            let k = 1.0 - (-dt * 9.0).exp();
            trail.at = Some(Point::new(from.x + (to.x - from.x) * k, from.y + (to.y - from.y) * k));
        }
        None
    }

    fn draw(&self, trail: &Trail, _: mouse::Cursor, bounds: Rectangle) -> Frame {
        let at = trail.at.unwrap_or(Point::new(-500.0, 0.0));
        let values = Uniforms {
            view: [bounds.width, bounds.height, 1.0, self.time],
            orbit: [self.orbit.x, self.orbit.y, self.core, self.strength],
            pointer: [at.x, at.y, self.charge, self.energy],
            wipe: [self.wipe.0.x, self.wipe.0.y, self.wipe.1, self.edge],
            icon_light: crate::holo::icon_light(),
            old: (&self.old).into(),
            new: (&self.new).into(),
        };
        Frame { values, logo: self.logo.clone() }
    }
}

pub struct Pipeline {
    pipeline: wgpu::RenderPipeline,
    uniforms: wgpu::Buffer,
    sampler: wgpu::Sampler,
    group: Option<(String, wgpu::BindGroup)>,
}

/// The emblem and ever smaller copies of it, so it stays smooth when drawn small.
fn mark(device: &wgpu::Device, queue: &wgpu::Queue, path: &str) -> wgpu::TextureView {
    let decoded = image::ImageReader::open(path).ok().and_then(|mut reader| {
        let mut limits = image::Limits::default();
        limits.max_image_width = Some(4096);
        limits.max_image_height = Some(4096);
        reader.limits(limits);
        reader.decode().ok()
    }).unwrap_or_else(|| image::load_from_memory(include_bytes!("../../../den/icon.png")).expect("bundled icon"));
    let small = decoded.resize(384, 384, image::imageops::FilterType::Triangle).into_rgba8();
    let mut picture = image::RgbaImage::new(384, 384);
    image::imageops::replace(&mut picture, &small, ((384 - small.width()) / 2).into(), ((384 - small.height()) / 2).into());
    // Premultiplied, or its edges would pick up the colour of nothing.
    for p in picture.pixels_mut() {
        let a = p.0[3] as u32;
        for c in &mut p.0[..3] {
            *c = (*c as u32 * a / 255) as u8;
        }
    }
    let (width, height) = picture.dimensions();
    let levels = width.min(height).ilog2() - 2;
    let texture = device.create_texture(&wgpu::TextureDescriptor {
        label: Some("emblem"),
        size: wgpu::Extent3d { width, height, depth_or_array_layers: 1 },
        mip_level_count: levels,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        // Not sRGB: we work on the values as they are on screen.
        format: wgpu::TextureFormat::Rgba8Unorm,
        usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
        view_formats: &[],
    });
    for level in 0..levels {
        let (w, h) = (width >> level, height >> level);
        let small = if level == 0 { picture.clone() } else { image::imageops::resize(&picture, w, h, image::imageops::FilterType::Triangle) };
        queue.write_texture(
            wgpu::TexelCopyTextureInfo { mip_level: level, ..texture.as_image_copy() },
            &small,
            wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(w * 4), rows_per_image: None },
            wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 },
        );
    }
    texture.create_view(&Default::default())
}

impl shader::Pipeline for Pipeline {
    fn new(device: &wgpu::Device, _queue: &wgpu::Queue, format: wgpu::TextureFormat) -> Self {
        let module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("scene"),
            source: wgpu::ShaderSource::Wgsl(include_str!("scene.wgsl").into()),
        });
        let uniforms = device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("scene"),
            size: size_of::<Uniforms>() as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("scene"),
            layout: None,
            vertex: wgpu::VertexState { module: &module, entry_point: Some("vs"), compilation_options: Default::default(), buffers: &[] },
            primitive: Default::default(),
            depth_stencil: None,
            multisample: Default::default(),
            fragment: Some(wgpu::FragmentState {
                module: &module,
                entry_point: Some("fs"),
                compilation_options: Default::default(),
                targets: &[Some(format.into())],
            }),
            multiview: None,
            cache: None,
        });
        let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            mag_filter: wgpu::FilterMode::Linear,
            min_filter: wgpu::FilterMode::Linear,
            mipmap_filter: wgpu::FilterMode::Linear,
            ..Default::default()
        });
        Self { pipeline, uniforms, sampler, group: None }
    }
}

impl shader::Primitive for Frame {
    type Pipeline = Pipeline;

    fn prepare(&self, p: &mut Pipeline, device: &wgpu::Device, queue: &wgpu::Queue, _: &Rectangle, viewport: &Viewport) {
        // Reuse the GPU texture between frames, including throughout a colour wipe.
        if p.group.as_ref().is_none_or(|(path, _)| path != &self.logo) {
            let entry = |binding, resource| wgpu::BindGroupEntry { binding, resource };
            let group = device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("scene"),
                layout: &p.pipeline.get_bind_group_layout(0),
                entries: &[
                    entry(0, p.uniforms.as_entire_binding()),
                    entry(1, wgpu::BindingResource::TextureView(&mark(device, queue, &self.logo))),
                    entry(2, wgpu::BindingResource::Sampler(&p.sampler)),
                ],
            });
            p.group = Some((self.logo.clone(), group));
        }
        let mut frame = self.values;
        frame.view[2] = viewport.scale_factor();
        queue.write_buffer(&p.uniforms, 0, bytemuck::bytes_of(&frame));
    }

    fn draw(&self, p: &Pipeline, pass: &mut wgpu::RenderPass<'_>) -> bool {
        pass.set_pipeline(&p.pipeline);
        let Some((_, group)) = &p.group else { return false };
        pass.set_bind_group(0, group, &[]);
        pass.draw(0..3, 0..1);
        true
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn the_shader_is_valid_and_matches_the_frame() {
        use naga::valid::{Capabilities, ValidationFlags, Validator};
        let source = include_str!("scene.wgsl");
        let module = naga::front::wgsl::parse_str(source).unwrap_or_else(|e| panic!("{}", e.emit_to_string(source)));
        Validator::new(ValidationFlags::all(), Capabilities::empty())
            .validate(&module)
            .unwrap_or_else(|e| panic!("{}", e.emit_to_string(source)));
        let (_, scene) = module.types.iter().find(|(_, t)| t.name.as_deref() == Some("Scene")).unwrap();
        assert_eq!(scene.inner.size(module.to_ctx()) as usize, size_of::<super::Uniforms>());
    }
}
