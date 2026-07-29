#!/bin/bash
# Ratan OS VM Setup - v2 (Simplified)
set -e
echo "🚀 Ratan OS VM Setup v2"

# Step 1: Install QEMU + noVNC (fast)
echo "📦 Installing QEMU + noVNC..."
sudo apt-get update -qq
sudo apt-get install -y -qq qemu-system-x86 qemu-utils websockify novnc wget curl 2>&1 | tail -1
echo "✅ QEMU: $(qemu-system-x86_64 --version | head -1)"

# Step 2: Download ISO using Node.js puppeteer (lighter than Python Playwright)
echo ""
echo "📥 Step 2: Downloading ISO (1.84GB)..."

# Install Node puppeteer
cd /tmp
npm init -y 2>/dev/null
npm install puppeteer 2>&1 | tail -1

# Download script
cat > /tmp/dl.js << 'JSEOF'
const puppeteer = require('puppeteer');
const fs = require('fs');

(async () => {
  const browser = await puppeteer.launch({ 
    headless: true, 
    args: ['--no-sandbox', '--disable-setuid-sandbox'] 
  });
  const page = await browser.newPage();
  const client = await page.target().createCDPSession();
  await client.send('Browser.setDownloadBehavior', {
    behavior: 'allow', downloadPath: '/tmp'
  });
  
  console.log('Loading gofile...');
  await page.goto('https://gofile.io/d/ues48O', { waitUntil: 'networkidle0', timeout: 30000 });
  await page.waitForTimeout(3000);
  
  console.log('Clicking download...');
  const [button] = await page.$x("//button[contains(text(),'Download')]");
  await button.click();
  
  // Wait for download
  await page.waitForTimeout(300000);
  
  // Move file
  const files = fs.readdirSync('/tmp').filter(f => f.endsWith('.iso'));
  if (files.length > 0) {
    fs.renameSync('/tmp/' + files[0], '/tmp/ratan-os.iso');
    console.log('✅ Downloaded: ' + fs.statSync('/tmp/ratan-os.iso').size + ' bytes');
  }
  await browser.close();
})();
JSEOF

node /tmp/dl.js

# Step 3: Create disk and start QEMU
if [ -f /tmp/ratan-os.iso ] && [ -s /tmp/ratan-os.iso ]; then
    echo "✅ ISO ready: $(du -h /tmp/ratan-os.iso | cut -f1)"
    qemu-img create -f qcow2 /tmp/ratan.qcow2 20G
    echo "🖥️ Starting QEMU..."
    qemu-system-x86_64 -m 2048M -smp 2 -cdrom /tmp/ratan-os.iso \
      -drive file=/tmp/ratan.qcow2,if=virtio -vga std -vnc :0 -daemonize \
      -netdev user,id=net0 -device virtio-net,netdev=net0
    sleep 2
    websockify -D --web=/usr/share/novnc/ 6080 localhost:5900
    echo "✅ RATAN OS RUNNING on port 6080! root / ratan"
else
    echo "⚠️ ISO download failed. Run manually: bash .devcontainer/setup.sh"
fi