#!/usr/bin/env bash
echo ""
echo "[setup] Running setup for ansible"
echo ""

if command -v brew &>/dev/null; then
  echo "[setup] Homebrew is already installed."
else
  echo "[setup] Installing Homebrew..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  echo "[setup] Homebrew installation complete."
fi

if command -v ansible &>/dev/null; then
  echo "[setup-ansible] Ansible is already installed."
else
  echo "[setup-ansible] Installing Ansible via Homebrew..."
  brew install ansible
  echo "[setup-ansible] Ansible installation complete."
fi

echo "[setup-ansible] Verifying all dependencies are installed for ansible..."

ansible-galaxy collection list community.general | grep -q 'community.general'
if [ $? -eq 0 ]; then
  echo "[setup-ansible] 'community.general' collection is already installed."
else
  echo "[setup-ansible] Installing 'community.general' collection..."
  ansible-galaxy collection install community.general
  echo "[setup-anisble] 'community.general' collection installation complete."
fi

echo ""
echo "[setup] Configured ansible."
echo ""
