// Shared with Skulk. Keep the standalone Fyzen build independent of the checkout.
pub const DEFAULT: &str = "mirai";

pub fn palette(name: &str, local: Option<&str>) -> toml::Table {
    let builtin = match name {
        "mirai" => include_str!("mirai/colors.toml"),
        "furarchy-vortex" => include_str!("furarchy-vortex/colors.toml"),
        "furarchy-aurora" => include_str!("furarchy-aurora/colors.toml"),
        "furarchy-ember" => include_str!("furarchy-ember/colors.toml"),
        "furarchy-midnight" => include_str!("furarchy-midnight/colors.toml"),
        "furarchy-navy" => include_str!("furarchy-navy/colors.toml"),
        "furarchy-synth" => include_str!("furarchy-synth/colors.toml"),
        "furarchy-twilight" => include_str!("furarchy-twilight/colors.toml"),
        _ => "",
    };
    local.and_then(|s| s.parse::<toml::Table>().ok())
        .filter(|colors| !colors.is_empty())
        .or_else(|| builtin.parse().ok())
        .unwrap_or_default()
}
