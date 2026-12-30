// The shell's own effects and emblem: one file each, never a copy.
fn main() {
    rt_build::App::new()
        .file("../../shell/shaders/holo.frag.qsb", "art/holo.frag.qsb")
        .file("../../shell/shaders/icon.frag.qsb", "art/icon.frag.qsb")
        .file("../../shell/assets/mirai-mark.svg", "art/mirai.svg")
        .build();
}
