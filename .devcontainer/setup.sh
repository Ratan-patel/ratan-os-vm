#!/bin/bash
set -e

echo "🚀 Ratan OS VM Setup"

# Install QEMU + noVNC + Playwright
echo "📦 Installing packages..."
sudo apt-get update -qq && sudo apt-get install -y -qq qemu-system-x86 qemu-utils websockify novnc python3-pip 2>&1 | tail -3

pip3 install playwright 2>&1 | tail -1
python3 -m playwright install chromium 2>&1 | tail -3

echo "✅ QEMU: $(qemu-system-x86_64 --version | head -1)"

# Download ISO via Playwright
echo "📥 Downloading Ratan OS ISO (1.84 GB)..."
python3 -c "
import asyncio, os
from playwright.async_api import async_playwright

async def main():
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True, args=['--no-sandbox'])
        ctx = await browser.new_context(accept_downloads=True)
        page = await ctx.new_page()
        await page.goto('https://gofile.io/d/ues48O', wait_until='networkidle', timeout=30000)
        await page.wait_for_timeout(2000)
        btn = await page.query_selector('button:has-text(\"Download\")')
        await btn.scroll_into_view_if_needed()
        async with page.expect_download(timeout=600000) as dl:
            await btn.click(force=True)
        download = await dl.value
        await download.save_as('/tmp/ratan-os-1.0.iso')
        print(f'Downloaded: {os.path.getsize(\"/tmp/ratan-os-1.0.iso\")} bytes')
        await browser.close()

asyncio.run(main())
"

echo "✅ ISO: $(du -h /tmp/ratan-os-1.0.iso | cut -f1)"

# Create disk and start QEMU
qemu-img create -f qcow2 /tmp/ratan.qcow2 20G
qemu-system-x86_64 -m 2048M -smp 2 -cdrom /tmp/ratan-os-1.0.iso -drive file=/tmp/ratan.qcow2,if=virtio -vga std -vnc :0 -daemonize -netdev user,id=net0 -device virtio-net,netdev=net0
sleep 2
websockify -D --web=/usr/share/novnc/ 6080 localhost:5900

echo "✅ RATAN OS RUNNING! Port 6080 | root / ratan"