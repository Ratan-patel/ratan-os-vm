#!/bin/bash
set -e
echo "🚀 Ratan OS VM Setup v3 (Python)"

# Step 1: Install QEMU + noVNC
echo "📦 QEMU + noVNC..."
sudo apt-get update -qq
sudo apt-get install -y -qq qemu-system-x86 qemu-utils websockify novnc python3-pip python3-venv 2>&1 | tail -1
echo "✅ QEMU: $(qemu-system-x86_64 --version | head -1)"

# Step 2: Install Playwright + Download ISO
echo "📥 Downloading ISO via Playwright (1.84GB)..."
pip3 install playwright 2>&1 | tail -1
python3 -m playwright install chromium 2>&1 | tail -3

python3 << 'PYEOF'
import asyncio, os
from playwright.async_api import async_playwright

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(headless=True, args=['--no-sandbox'])
        ctx = await b.new_context(accept_downloads=True)
        page = await ctx.new_page()
        print("Loading gofile.io/d/ues48O...")
        await page.goto('https://gofile.io/d/ues48O', wait_until='networkidle', timeout=30000)
        await page.wait_for_timeout(2000)
        btn = await page.query_selector('button:has-text("Download")')
        await btn.scroll_into_view_if_needed()
        print("Downloading...")
        async with page.expect_download(timeout=600000) as dl:
            await btn.click(force=True)
        d = await dl.value
        await d.save_as('/tmp/ratan-os.iso')
        print(f"Done: {os.path.getsize('/tmp/ratan-os.iso')} bytes")
        await b.close()

asyncio.run(main())
PYEOF

# Step 3: Start QEMU
if [ -f /tmp/ratan-os.iso ] && [ "$(stat -c%s /tmp/ratan-os.iso)" -gt 1000000000 ]; then
    echo "✅ ISO: $(du -h /tmp/ratan-os.iso | cut -f1)"
    echo "🖥️ Starting QEMU..."
    qemu-img create -f qcow2 /tmp/ratan.qcow2 20G
    qemu-system-x86_64 -m 2048M -smp 2 \
      -cdrom /tmp/ratan-os.iso \
      -drive file=/tmp/ratan.qcow2,if=virtio \
      -vga std -vnc :0 -daemonize \
      -netdev user,id=net0 -device virtio-net,netdev=net0
    sleep 2
    websockify -D --web=/usr/share/novnc/ 6080 localhost:5900
    echo "✅ RATAN OS LIVE on port 6080! root / ratan"
else
    echo "❌ ISO download failed"
fi