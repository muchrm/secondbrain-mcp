# SecondBrain MCP

บริการนี้เปิดให้ MCP อ่าน index.md กับ wiki/projects และอ่านหรือสร้างโน้ตใน inbox ของ SecondBrain บน iCloud Drive ตัวโปรเจกต์เก็บเฉพาะโค้ดและค่าตั้งต้น

## เปิดใช้งานบน Mac mini

เปิด OrbStack และใช้ Docker network ชื่อ mcp-internal ร่วมกับ Proxy คำสั่ง up จะ build จาก Dockerfile ด้วย BuildKit และเตรียม volumes เมื่อเริ่มครั้งแรก โดยใช้ไฟล์ release ของ obsidian-mcp 6.0.1 สำหรับ ARM64 หรือ AMD64 ที่ตรวจ SHA-256 แล้ว ฐาน Debian sid และ nginx:stable-alpine ยังเป็นแท็กที่เปลี่ยนได้

หากมี volumes จากการติดตั้งเดิมแล้ว ใช้ `docker compose up -d --build --wait` ได้โดยตรง การเปลี่ยน image อาจตัดการเชื่อมต่อชั่วคราว โดยยังใช้ token และข้อมูลเดิม

```bash
cd ~/Documents/secondbrain-mcp
bash scripts/brain.sh up
bash scripts/brain.sh status
```

รอ BRAIN INTERNAL OK และตรวจว่าทั้งสองบริการ healthy ถ้าใช้ Vault คนละตำแหน่งให้ export BRAIN_VAULT เป็น absolute path ก่อนใช้ทุกคำสั่ง ค่าเริ่มต้นคือ ~/Library/Mobile Documents/iCloud~md~obsidian/Documents/SecondBrain

- brain-mcp ฟังบน loopback พอร์ต 37842 และตรวจ Bearer token
- brain-forward ใช้ network namespace เดียวกัน ส่งต่อจาก http://brain-mcp:8080/mcp ใน mcp-internal ไม่มีการ publish port บน host
- healthcheck ตรวจว่าอ่าน index.md ด้วย token ได้ และการเรียกผ่านตัวส่งต่อแบบไม่มี token ได้ 401
- Docker volumes secondbrain-local_state และ secondbrain-local_root เก็บข้อมูลที่ต้องอยู่ข้ามการเริ่มใหม่ อย่าลบเพื่อแก้ปัญหา startup
- MCP เปิด note_read, search_text, vault_list และ note_create เท่านั้น ทุกแอปที่ผ่าน Proxy ใช้สิทธิ์ชุดเดียวกัน รวมถึงอ่าน Inbox ได้ เก็บข้อมูลส่วนตัวไว้นอกส่วนที่แชร์

## เชื่อม Proxy เมื่อพร้อม

ตรวจว่า Cloudflare Access จำกัดเฉพาะบัญชีที่ต้องการ แล้วรันคำสั่งนี้ครั้งเดียวหลังบริการภายในพร้อม

```bash
bash scripts/brain.sh connect
```

คำสั่งค้นหา Compose project ของ mcp-proxy ที่กำลังทำงาน สำรอง .env และ routes.yaml ใน ~/.local/share/secondbrain-mcp/proxy-backups ใส่ BRAIN_MCP_TOKEN ลง .env เพิ่ม /brain แล้ว recreate เฉพาะ mcp-proxy จึงอาจทำให้ session เดิมหลุด ระบบจะพยายามคืนไฟล์เดิมหากตรวจไม่ผ่าน สำเนามี secret ห้ามแชร์หรือ commit

BRAIN PROXY 401 OK ยืนยันเฉพาะว่าปลายทางตอบปฏิเสธคำขอไม่มี token ให้เชื่อม URL /brain ของโดเมนเดิมจาก client แล้วลองอ่าน index.md แยกอีกครั้ง ตรวจว่าโน้ตนอกขอบเขตอ่านไม่ได้ก่อนใช้จริง

## หยุดและย้อนกลับ

```bash
bash scripts/brain.sh stop
```

คำสั่ง stop ปิดบริการและเก็บ volumes ไว้ ถ้าเคย connect แล้วให้เอา brain ออกจาก routes.yaml และ BRAIN_MCP_TOKEN ออกจาก .env ของ Proxy แล้วรัน docker compose up -d --no-deps --force-recreate --wait mcp-proxy จากโฟลเดอร์ Proxy ตรวจ diff ก่อนใช้ไฟล์สำรองเพื่อป้องกันการทับค่าที่แก้ภายหลัง
