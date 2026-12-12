#!/usr/bin/env bash

# Fedora-specific dotfiles installation script

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source the shared utilities
source "$SCRIPT_DIR/../shared/install-utils.sh"

# Enable third-party repositories
enable_third_party_repos() {
    echo "Enabling third-party repositories..."

    # Enable RPM Fusion repositories
    sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm

    # Enable Terra repository
    #sudo dnf install -y --nogpgcheck --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' terra-release

    # Install app-stream metadata
    sudo dnf group upgrade -y core
    sudo dnf4 group install -y core

    # [WSL2] Flatpak/Flathub solo se usaba para GNOME Extension Manager; no hay GNOME Shell en WSL
    # # Remove the limited Fedora repo
    # flatpak remote-delete fedora --force 2>/dev/null || true

    # # Enable Flathub repository
    # flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    # flatpak update --appstream -y --noninteractive

    # # Install Extensions flatpak
    # echo "Installing GNOME Extensions flatpak..."
    # flatpak install -y flathub com.mattjakeman.ExtensionManager

    echo "Third-party repositories enabled."
}

# Fedora-specific package installation
install_fedora_packages() {
    echo "Installing Fedora packages..."

    # Update OS
    sudo dnf upgrade -y

    # Install basic development tools
    sudo dnf install -y zsh curl wget git
    sudo dnf group install -y development-tools
    sudo dnf install -y procps-ng curl file
    sudo dnf5 install @development-tools -y

    # Install archive tools
    sudo dnf install -y unrar

    # [WSL2] Terminal no usada en WSL
    # #Install Ghostty terminal emulator
    # sudo dnf copr enable -y scottames/ghostty
    # sudo dnf install -y ghostty

    # [WSL2] Terminal no usada en WSL (incluye symlink y lanzador .desktop)
    # Install Kitty terminal emulator
    # curl -L https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin
    # sudo ln -s ~/.local/kitty.app/bin/kitty /usr/bin/kitty
    # cp ~/.local/kitty.app/share/applications/kitty.desktop ~/.local/share/applications sed -i "s|Icon=kitty|Icon=/home/$USER/.local/kitty.app/share/icons/hicolor/256x256/apps/kitty.png|g" ~/.local/share/applications/kitty.desktop    

    # [WSL2] Vicinae es un lanzador de aplicaciones de escritorio; no aplica en WSL
    # Install Vicinae (file manager)
    # sudo dnf copr enable -y  quadratech188/vicinae
    # sudo dnf install -y vicinae

    # [WSL2] KVM anidado requiere configuración de hardware del lado de Windows
    # # Enable KVM for Android Emulator
    # sudo dnf5 install @virtualization -y
    # sudo usermod -aG kvm $(whoami)

    # Install ranger file manager
    echo "Install Ranger File Manager and Configs..."
    sudo dnf install -y ranger
    sudo dnf install -y w3m w3m-img
}

# [WSL2] Función conservada pero no se llama en WSL (drivers los provee Windows en /usr/lib/wsl/lib)
# Install GPU drivers
install_gpu_drivers() {
   echo "Detecting GPU and installing appropriate drivers..."

   # Check for NVIDIA GPU
   if lspci | grep -i nvidia >/dev/null; then
       echo "NVIDIA GPU detected. Installing NVIDIA drivers..."
       sudo dnf update -y
       sudo dnf install -y akmod-nvidia
       sudo dnf install -y xorg-x11-drv-nvidia-cuda

       echo "NVIDIA drivers installed. Checking kernel module..."
       echo "Waiting 5 minutes for kernel module to build..."
       sleep 300

       if modinfo -F version nvidia 2>/dev/null; then
           echo "NVIDIA kernel module built successfully."
       else
           echo "NVIDIA kernel module not ready yet. Check 'modinfo -F version nvidia' after reboot."
       fi

       echo "NVIDIA setup complete. Reboot recommended."

   # Check for AMD GPU
   elif lspci | grep -i amd >/dev/null || lspci | grep -i radeon >/dev/null; then
       echo "AMD GPU detected. Installing AMD drivers..."
       sudo dnf swap -y mesa-va-drivers mesa-va-drivers-freeworld
       sudo dnf swap -y mesa-vdpau-drivers mesa-vdpau-drivers-freeworld
       sudo dnf swap -y mesa-va-drivers.i686 mesa-va-drivers-freeworld.i686 || echo "32-bit mesa-va-drivers not found, skipping"
       sudo dnf swap -y mesa-vdpau-drivers.i686 mesa-vdpau-drivers-freeworld.i686 || echo "32-bit mesa-vdpau-drivers not found, skipping"
       echo "AMD drivers installed."

   else
       echo "No NVIDIA or AMD GPU detected, skipping GPU driver installation."
   fi
}

# Update firmware
update_firmware() {
    echo "Updating firmware..."

    sudo fwupdmgr refresh --force
    sudo fwupdmgr get-devices # Lists devices with available updates
    sudo fwupdmgr get-updates # Fetches list of available updates
    sudo fwupdmgr update --assume-yes || echo "No firmware updates available or update failed"

    echo "Firmware update completed."
}

# Install multimedia codecs and packages
install_multimedia() {
    echo "Installing multimedia codecs and packages..."

    sudo dnf4 group install -y multimedia
    sudo dnf swap -y 'ffmpeg-free' 'ffmpeg' --allowerasing                                                   # Switch to full FFMPEG
    sudo dnf upgrade -y @multimedia --setopt="install_weak_deps=False" --exclude=PackageKit-gstreamer-plugin # Installs gstreamer components. Required if you use Gnome Videos and other dependent applications
    sudo dnf group install -y sound-and-video                                                                # Installs useful Sound and Video complementary packages
    sudo dnf install -y ffmpeg-libs
    # [WSL2] VA-API usa la GPU directamente; en WSL la aceleración la gestiona Windows
    # sudo dnf install -y libva libva-utils
    sudo dnf install -y openh264 gstreamer1-plugin-openh264 mozilla-openh264
    sudo dnf config-manager setopt fedora-cisco-openh264.enabled=1

    echo "Multimedia packages installed."
}

# Configure system services
configure_services() {
    echo "Configuring system services..."

    sudo systemctl disable NetworkManager-wait-online.service

    echo "System services configured."
}

# Configure lid switch behavior to allow clamshell mode
configure_lid_switch() {
    echo "Configuring lid switch behavior for clamshell mode..."

    local config_file="/etc/systemd/logind.conf.d/logind.conf"

    # Create the directory if it doesn't exist
    sudo mkdir -p "$(dirname "$config_file")"

    # Write the configuration using a heredoc
    sudo tee "$config_file" >/dev/null <<'EOF'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
EOF
    echo "Lid switch behavior configured."
}

# Set hostname
set_hostname() {
    echo "Current hostname: $(hostnamectl --static)"
    read -p "Enter new hostname (or press Enter to keep current): " new_hostname

    if [[ -n "$new_hostname" ]]; then
        sudo hostnamectl set-hostname "$new_hostname"
        echo "Hostname set to: $new_hostname"
    else
        echo "Keeping current hostname."
    fi
}

# Cleanup unwanted packages
cleanup_packages() {
    echo "Cleaning up unwanted packages..."

    #Remove LibreOffice completely (quote the wildcard for zsh compatibility)
    sudo dnf remove -y "libreoffice*"

    # Clean up orphaned packages
    sudo dnf autoremove -y

    echo "Package cleanup completed."
}

# Main setup function for Fedora
setup_fedora() {
    echo -e "Setting up dotfiles for Fedora...\n"

    # Suppress login message
    suppress_login_message

    # Set hostname
    # [WSL2] El hostname en WSL se define en /etc/wsl.conf; hostnamectl no aplica
    # set_hostname

    # Prompt for Git details
    prompt_for_git_config

    # Configure DNS servers
    # [WSL2] WSL genera /etc/resolv.conf; reiniciar systemd-resolved puede dejar sin red
    # configure_dns

    # Update firmware
    # [WSL2] fwupd no tiene acceso al firmware real desde WSL
    # update_firmware

    # Enable third-party repositories
    enable_third_party_repos

    # Install Fedora-specific packages
    install_fedora_packages

    # Apply Git configuration
    apply_git_config

    # Install multimedia codecs and packages
    install_multimedia

    # Install GPU drivers
    # [WSL2] WSL usa los drivers GPU de Windows; akmod-nvidia no puede cargarse en el kernel de WSL
    # install_gpu_drivers

    # Configure system services
    # [WSL2] NetworkManager no existe en WSL
    # configure_services

    #Configure lid switch for clamshell mode
    # [WSL2] No hay tapa de portátil en WSL
    # configure_lid_switch

    # Install Homebrew and packages (before changing shell)
    install_brew
    install_brew_packages

    # Install Node.js and global npm packages (after brew packages which includes fnm)
    install_node_and_tools

    #Intall AI Tools
    install_ai_tools

    # Install fonts
    install_linux_fonts

    # Cleanup unwanted packages
    cleanup_packages

    # Create dotfile symlinks (this will overwrite .bashrc)
    create_symlinks

    # Setup ZSH as default shell (last step)
    setup_zsh_shell

    # Print completion message
    print_completion
}

# Detect OS and run setup
os_type="$(uname)"
if [[ "$os_type" != "Linux" ]]; then
    echo "This script is designed for Fedora Linux only."
    echo "Detected OS: $os_type"
    exit 1
fi

# Check if running on Fedora
if ! command -v dnf &>/dev/null; then
    echo "This script requires dnf package manager (Fedora)."
    exit 1
fi

echo "Fedora detected. Starting installation..."

# Ask for the administrator password upfront
sudo -v

# Setup unattended authentication (keeps sudo alive and prevents password dialogs)
setup_unattended_auth

# Run the main setup
setup_fedora
