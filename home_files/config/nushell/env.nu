## Nushell environment configuration
## ~/.config/nushell/env.nu

# Share the Starship prompt configuration with Bash and Zsh.
$env.STARSHIP_CONFIG = ($env.HOME | path join ".config" "starship" "starship.toml")
$env.STARSHIP_SHELL = "nu"

# Resolve project tools through mise when launched independently of Bash or Zsh.
let mise_data = ($env.MISE_DATA_DIR? | default (($env.XDG_DATA_HOME? | default ($env.HOME | path join ".local" "share")) | path join "mise"))
let mise_shims = ($mise_data | path join "shims")
if ($mise_shims | path exists) {
    $env.PATH = ($env.PATH | where {|dir| $dir != $mise_shims } | prepend $mise_shims)
}

# Atuin shell history — session UUID (must be set before config.nu sources init.nu)
if not (which atuin | is-empty) {
    $env.ATUIN_SESSION = (atuin uuid)
}

