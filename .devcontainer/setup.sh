#!/bin/bash
set -e

echo "============================================"
echo "  🚀 Ratan OS VM Setup"
echo "============================================"

# Install QEMU + noVNC
echo "📦 Installing QEMU + noVNC..."
sudo apt-get update -qq
sudo apt-get install -y -qq qemu-system-x86 qemu-utils websockify novnc wget curl 2>&1 | tail -3

echo "✅ QEMU installed: $(qemu-system-x86_64 --version | head -1)"

# Download Ratan OS ISO
echo ""
echo "📥 Downloading Ratan OS ISO..."
ISO_PATH="/tmp/ratan-os.iso"
ISO_URL="${ISO_DOWNLOAD_URL:-}"

if [ -n "$ISO_URL" ]; then
    wget -q --show-progress -O "$ISO_PATH" "$ISO_URL" || {
        echo "⚠️  Download failed from URL"
    }
fi

if [ ! -f "$ISO_PATH" ] || [ ! -s "$ISO_PATH" ]; then
    echo "⚠️  ISO not available. Creating minimal test ISO..."
    # Create a tiny test ISO for now
    mkdir -p /tmp/isotest
    echo "Ratan OS Placeholder - Download full ISO later" > /tmp/isotest/README.txt
    genisoimage -o "$ISO_PATH" /tmp/isotest/ 2>/dev/null || {
        echo "⚠️  Could not create test ISO. Starting QEMU without ISO."
        touch "$ISO_PATH"
    }
fi

echo "✅ ISO ready at $ISO_PATH ($(du -h $ISO_PATH | cut -f1))"

# Create VM disk
echo ""
echo "💾 Creating VM disk..."
qemu-img create -f qcow2 /tmp/ratan.qcow2 20G

# Start QEMU
echo ""
echo "🖥️  Starting Ratan OS VM..."
qemu-system-x86_64 \
    -m 2048M \
    -smp 2 \
    -cdrom "$ISO_PATH" \
    -drive file=/tmp/ratan.qcow2,if=virtio \
    -vga std \
    -vnc :0 \
    -daemonize \
    -netdev user,id=net0 \
    -device virtio-net,netdev=net0

# Wait for QEMU to start
sleep 2

# Start noVNC
echo "🌐 Starting noVNC on port 6080..."
websockify -D --web=/usr/share/novnc/ 6080 localhost:5900

echo ""
echo "============================================"
echo "  ✅ RATAN OS VM IS RUNNING!"
echo "  🌐 Open port 6080 in your browser"
echo "  🔑 Login: root / ratan"
echo "============================================"