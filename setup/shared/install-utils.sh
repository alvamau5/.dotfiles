#!/usr/bin/env bash

# Shared utility functions for dotfiles installation

# Function to create temporary polkit rule to prevent graphical password dialogs
setup_polkit_nopasswd() {
    echo "Setting up polkit rule to prevent password dialogs..."
    echo 'polkit.addRule(function(action, subject) {
    if (subject.isInGroup("wheel")) {
        return polkit.Result.YES;
    }
});' | sudo tee /etc/polkit-1/rules.d/99-temporary-install.rules >/dev/null
    echo "Polkit rule created."
}

# Function to clean up temporary polkit rule
cleanup_polkit_rule() {
    sudo rm -f /etc/polkit-1/rules.d/99-temporary-install.rules
}

# Function to setup authentication for unattended installation
setup_unattended_auth() {
    echo "Configuring authentication for unattended installation..."

    # [WSL2] En WSL normalmente no hay polkit ni /etc/polkit-1/rules.d
    # # Create polkit rule
    # setup_polkit_nopasswd

    # Start a background loop to keep sudo active.
    # This loop is started directly, avoiding subshell issues.
    while true; do
        sudo -n true
        sleep 30
    done 2>/dev/null &
    KEEPALIVE_PID=$!

    # Setup a trap to kill the background process and clean up the polkit rule on exit.
    # This now traps EXIT, INT (Ctrl+C), and TERM signals for more robust cleanup.
    # [WSL2] Se quitó cleanup_polkit_rule de la trap (no se crea regla polkit)
    trap "echo -e '\nCleaning up authentication helpers...'; kill $KEEPALIVE_PID &>/dev/null" EXIT INT TERM

    echo "Authentication configured. Sudo will stay active and no password dialogs will appear."
    echo
}

# Function to check if a command exists
check_command() {
    local cmd="$1"
    command -v "$cmd" &>/dev/null
}

# Suppress login message
# This creates ~/.hushlogin file which suppresses the login message that appears
# when you open a new shell. The message typically looks like:
#   Last login: Wed Oct 26 10:30:45 on ttys000
# Creating this empty file tells the shell to skip displaying that message.
suppress_login_message() {
    echo "Suppressing login message..."
    touch ~/.hushlogin
    echo "Login message suppressed."
}

# Prompt for Git user details to be applied later
prompt_for_git_config() {
    echo "Enter your details for Git configuration."
    read -p "Enter your full name: " git_name
    read -p "Enter your email: " git_email

    export GIT_CONFIG_NAME="$git_name"
    export GIT_CONFIG_EMAIL="$git_email"
}

# Apply stored Git configuration
apply_git_config() {
    if [[ -n "$GIT_CONFIG_NAME" && -n "$GIT_CONFIG_EMAIL" ]]; then
        echo "Applying Git configuration..."
        git config --global user.name "$GIT_CONFIG_NAME"
        git config --global user.email "$GIT_CONFIG_EMAIL"
        echo "Git user name and email have been set."
    else
        echo "Git user details not provided, skipping Git configuration."
    fi
}

install_catpuccin_themes() {
    if [[ -d ~/.config/kitty/plugins/catppuccin ]]; then
      echo "Catppuccin themes for Kitty already installed."
      return
    fi

    mkdir -p ~/.config/tmux/plugins/catppuccin
    git clone -b v2.1.3 https://github.com/catppuccin/tmux.git ~/.config/tmux/plugins/catppuccin/tmux
}

# Install Homebrew
install_brew() {
    if check_command brew; then
        echo "Homebrew is already installed."
    else
        echo "Installing Homebrew..."
        NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi

    echo "Setting up Homebrew environment..."

    # Source brew for current session
    if [[ "$(uname)" == "Darwin" ]]; then
        # macOS
        eval "$(/opt/homebrew/bin/brew shellenv)"
    else
        # Linux
        eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
    fi

    # Add to shell config
    # brew shellenv is already in config/zshrc — only append for non-zsh shells
    if [[ "$SHELL" != *"zsh" ]]; then
        grep -q "brew shellenv" ~/.zshrc 2>/dev/null || echo 'eval "$(brew shellenv)"' >>~/.zshrc
    fi
}

# Create symlinks for dotfiles
create_symlinks() {
    echo "Removing existing dotfiles..."
    rm -rf ~/.vim ~/.vimrc ~/.zshrc ~/.config/nvim ~/.config/ghostty ~/.config/kitty ~/.config/ranger ~/.config/yazi ~/projects 2>/dev/null

    echo "Creating symlinks..."
    mkdir -p ~/projects ~/.config ~/.config/tmux

    ln -s ~/.dotfiles/config/zshrc ~/.zshrc
    ln -s ~/.dotfiles/config/nvim ~/.config/nvim
    ln -s ~/.dotfiles/config/tmux.conf ~/.config/tmux/tmux.conf
    # [WSL2] Configs de terminales no usadas en WSL
    # ln -s ~/.dotfiles/config/ghostty ~/.config/ghostty
    # ln -s ~/.dotfiles/config/kitty ~/.config/kitty
    ln -s ~/.dotfiles/config/ranger ~/.config/ranger
    ln -s ~/.dotfiles/config/yazi ~/.config/yazi
    ln -s ~/.dotfiles/config/starship.toml ~/.config/starship.toml
}

# Install common brew packages
install_brew_packages() {
    brew update

echo "Installing packages brew"
        brew update

        brew install neovim
        brew install nvm
        brew install gh
        brew install starship
        brew install zsh-autosuggestions
        brew install zsh-syntax-highlighting
        brew install zsh-completions
        brew install yazi ffmpegthumbnailer ffmpeg sevenzip jq poppler fd ripgrep fzf zoxide imagemagick font-symbols-only-nerd-font

    if ! check_command fzf; then
        brew install fzf
        # Add FZF shortcuts non-interactively (enable all features)
        "$(brew --prefix)"/opt/fzf/install --all
    fi
}

# Install AI CLI tools
install_ai_tools() {
    echo "Installing AI CLI tools..."

    # Claude Code (native installer, auto-updates)
    if check_command claude; then
        echo "Claude Code is already installed."
    else
        curl -fsSL https://claude.ai/install.sh | bash
    fi

    # OpenCode
    if check_command opencode; then
        echo "OpenCode is already installed."
    else
        curl -fsSL https://opencode.ai/install | bash
    fi

    # Gemini CLI (via Bun)
    if check_command gemini; then
        echo "Gemini CLI is already installed."
    else
        bun install -g @google/gemini-cli
    fi

    echo "AI CLI tools installed."
}

# Setup ZSH as default shell
setup_zsh_shell() {
    # Check if the current shell is already zsh
    if [[ "$SHELL" == *"zsh" ]]; then
        echo "ZSH is the default shell."
    else
        # Get the path of zsh
        zsh_path=$(which zsh)

        # Change the default shell to zsh for future logins
        echo "Setting up zsh as your default shell..."
        if chsh -s "$zsh_path"; then
            echo "Setup complete. Log out and back in to start using zsh as your default shell."
        else
            echo "Error: Failed to change the default shell."
            echo "Please try running 'chsh -s $(which zsh)' manually."
        fi
    fi
}

# Install fonts for Linux
install_linux_fonts() {
    # Install Fonts
    mkdir -p ~/.local/share/fonts
    echo "Installing Cascadia"
    wget -qO- $(curl -s https://api.github.com/repos/microsoft/cascadia-code/releases/latest | grep browser_download_url | grep zip | cut -d '"' -f 4) -O cascadia.zip
    unzip -o cascadia.zip -d ~/.local/share/fonts
    rm cascadia.zip
    fc-cache -fv
}

# Configure DNS servers
configure_dns() {
    echo "Configuring DNS servers..."

    sudo mkdir -p /etc/systemd/resolved.conf.d
    echo -e "[Resolve]\nDNS=8.8.8.8 8.8.4.4\nFallbackDNS=1.1.1.1 1.0.0.1" | sudo tee /etc/systemd/resolved.conf.d/99-global-dns.conf >/dev/null
    sudo systemctl restart systemd-resolved

    echo "DNS configured with Google DNS (primary) and Cloudflare DNS (fallback)."
}

# Install Node.js
install_node_and_tools() {
    brew install fnm
    echo "Installing Node.js using fnm..."
    eval "$(fnm env)"

    fnm install --latest
    fnm use latest
    fnm default latest

    echo "Node.js installed."
}

# Print completion message
print_completion() {
    echo -e "\n\n\n\nAll systems operational!"
    echo ""
    echo "Your development environment is ready! Blast off!"
}
