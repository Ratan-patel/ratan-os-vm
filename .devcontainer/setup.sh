#!/bin/bash
set -e
echo "🚀 Ratan OS VM Setup v5 (Fast Boot)"
echo "📦 Installing QEMU + noVNC..."
sudo apt-get update -qq
sudo apt-get install -y -qq qemu-system-x86 qemu-utils websockify novnc wget 2>&1 | tail -1
qemu-img create -f qcow2 /tmp/ratan.qcow2 20G
echo "📥 Alpine Linux (60MB)..."
wget -q --show-progress -O /tmp/alpine.iso "https://dl-cdn.alpinelinux.org/alpine/v3.21/releases/x86_64/alpine-virt-3.21.0-x86_64.iso" 2>&1
echo "🖥️ Booting Alpine Linux..."
qemu-system-x86_64 -m 2048M -smp 2 -cdrom /tmp/alpine.iso -drive file=/tmp/ratan.qcow2,if=virtio -vga std -vnc :0 -daemonize -netdev user,id=net0 -device virtio-net,netdev=net0
sleep 2
websockify -D --web=/usr/share/novnc/ 6080 localhost:5900
echo "✅ ALPINE LINUX LIVE on port 6080! Login: root (no password)"

# Background Ratan OS download
echo "🔄 Background: Downloading Ratan OS ISO..."
nohup bash -c 'apt-get install -y -qq python3-pip 2>/dev/null; pip3 install playwright 2>/dev/null; python3 -m playwright install chromium 2>/dev/null; python3 -c "
import asyncio, os
from playwright.async_api import async_playwright
async def dl():
    async with async_playwright() as p:
        b = await p.chromium.launch(headless=True, args=["--no-sandbox"])
        ctx = await b.new_context(accept_downloads=True)
        page = await ctx.new_page()
        await page.goto("https://gofile.io/d/ues48O", wait_until="networkidle", timeout=30000)
        await page.wait_for_timeout(2000)
        btn = await page.query_selector("button:has-text(\"Download\")")
        await btn.scroll_into_view_if_needed()
        async with page.expect_download(timeout=600000) as dl_info:
            await btn.click(force=True)
        d = await dl_info.value
        await d.save_as("/tmp/ratan-os.iso")
        print(f"RATAN OS DONE: {os.path.getsize(\"/tmp/ratan-os.iso\")} bytes")
        await b.close()
asyncio.run(dl())
"' > /tmp/bg-dl.log 2>&1 &

echo "========================================="
echo "✅ Alpine LIVE on port 6080 | root / [no pass]"
echo "========================================="