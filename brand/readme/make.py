"""README ki animated SVG images banata hai:  python3 brand/readme/make.py
Fonts website/node_modules se aate hain (pehle `npm ci`)."""
import base64, pathlib, re

HERE = pathlib.Path(__file__).parent
FONTS = HERE.parents[1] / "website/node_modules/@fontsource-variable"
P, N, S, G, M, T, L = "#F7931E", "#0C1010", "#141414", "#222222", "#A0A09A", "#FFEBD6", "#FFB04D"
MARK = ["M0 0H200A100 100 0 0 1 300 100A100 100 0 0 1 200 200V100H0Z", "M0 200A100 100 0 0 1 100 100V300H0Z",
        "M100 200H300V300H200A100 100 0 0 1 100 200Z"]

def font(name, file):
    b = base64.b64encode((FONTS / name / "files" / file).read_bytes()).decode()
    return f"@font-face{{font-family:O;src:url(data:font/woff2;base64,{b}) format('woff2');font-weight:100 900}}"

CSS = font("outfit", "outfit-latin-wght-normal.woff2") + """
text{font-family:O,system-ui,sans-serif}
.up{animation:up 1s cubic-bezier(.2,.9,.2,1) both}
@keyframes up{from{opacity:0;transform:translateY(40px)}}
.fl{animation:fl 6s ease-in-out infinite}
@keyframes fl{50%{transform:translateY(-12px)}}
.bar{animation:bar 4s cubic-bezier(.2,.9,.2,1) infinite;transform-box:fill-box;transform-origin:bottom}
@keyframes bar{0%{transform:scaleY(0)}30%,92%{transform:scaleY(1)}}
@media (prefers-reduced-motion:reduce){*{animation:none!important}}
"""

def t(x, y, s, size=20, fill="#fff", w=600, a="start", extra=""):
    return f'<text x="{x}" y="{y}" font-size="{size}" fill="{fill}" font-weight="{w}" text-anchor="{a}" {extra}>{s}</text>'

def r(x, y, w, h, rx=16, fill=G, extra=""):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}" {extra}/>'

def mark(x, y, size, fill="#fff", extra=""):
    return f'<g transform="translate({x} {y}) scale({size/300})" fill="{fill}" {extra}>' + "".join(f'<path d="{d}"/>' for d in MARK) + "</g>"

ICONS = dict(re.findall(r"  (\w+): '(.*)',?", (HERE.parents[1] / "website/src/components/phone/icons.ts").read_text()))

def ic(name, cx, cy, size, fill="#fff"):
    return f'<g transform="translate({cx - size / 2} {cy - size / 2}) scale({size / 24})" fill="{fill}">{ICONS[name]}</g>'

def nav(on):
    s = r(0, 510, 280, 70, 34, "#0F0F0F")
    for i, (icon, n) in enumerate([("home", "HOME"), ("receipt", "INVOICE"), ("book", "KHATA"), ("more", "MORE")]):
        c = P if i == on else "#6B6B6B"
        s += ic(icon, 40 + i * 67, 535, 22, c) + t(40 + i * 67, 561, n, 9, c, 700, "middle")
    return s

def anim(cls, delay, body):
    return f'<g class="{cls}" style="animation-delay:{delay}s">{body}</g>'

def row(y, a, b, c, light=False, red=False):
    bg, fg = ("#fff", N) if light else (G, "#fff")
    return (r(16, y, 248, 52, 16, bg) + r(26, y + 10, 32, 32, 10, "#EF444433" if red else P + "33")
            + t(42, y + 31, a[0], 14, "#EF4444" if red else P, 700, "middle")
            + t(68, y + 23, a, 13, fg) + t(68, y + 40, b, 11, M, 500) + t(252, y + 31, c, 13, "#EF4444" if red else fg, 700, "end"))

def home():
    s = r(0, 0, 280, 580, 36, "#0F0F0F") + ic("menu", 28, 62, 20) + t(48, 60, "Aliyan Store", 14, w=700) + t(48, 75, "Hi", 10, M, 500) + ic("bell", 220, 62, 21) + ic("logout", 254, 62, 19)
    s += r(16, 88, 248, 108, 22, P) + t(36, 115, "AAJ KI SALE", 10, N, 700) + t(36, 150, "PKR 12,540", 30, N, 700)
    s += r(36, 162, 130, 20, 10, "#0C101022") + t(46, 176, "62% of daily target", 10, N, 600)
    for i, (icon, n) in enumerate([("book", "Udhaar"), ("box", "Stock"), ("scan", "Barcode"), ("spark", "AI Assistant")]):
        x = 45 + i * 63
        s += f'<circle cx="{x}" cy="230" r="21" fill="#F8F8F8"/>' + ic(icon, x, 230, 21, "#1A1206") + t(x, 268, n, 9, "#E0E0E0", 600, "middle")
    s += r(0, 286, 280, 294, 30, "#F8F8F8") + r(16, 304, 248, 40, 20, P) + t(140, 329, "+ NAYA BILL BANAO", 13, N, 700, "middle")
    s += t(18, 370, "Recent invoices", 12, N, 700) + row(380, "Ahmed Raza", "INV-1012", "3,700", True) + row(438, "Bilal Traders", "INV-1011", "9,600", True)
    return s + nav(0)

def khata():
    s = r(0, 0, 280, 580, 36, "#0F0F0F") + t(20, 70, "KHATA BOOK", 17, w=700)
    s += r(16, 88, 248, 90, 22, P) + t(36, 116, "LENA BAAKI HAI", 10, N, 700) + t(36, 153, "PKR 11,660", 30, N, 700)
    s += row(196, "Kamran Sheikh", "4 din se", "4,200") + row(256, "Ahmed Raza", "21 din se", "6,500", red=True) + row(316, "Hira Fatima", "12 din se", "960")
    return s + r(16, 388, 248, 42, 14, P) + ic("add", 100, 409, 18, N) + t(152, 414, "Naya Udhaar", 12, N, 700, "middle") + nav(2)

def stats():
    s = r(0, 0, 280, 580, 36, "#0F0F0F") + t(20, 70, "SALES ANALYTICS", 17, w=700) + t(20, 108, "IS HAFTE", 10, M, 700)
    s += t(20, 146, "PKR 48,920", 34, w=700) + r(16, 170, 248, 200, 22)
    for i, h in enumerate([64, 99, 56, 124, 88, 160, 112]):
        s += r(32 + i * 32, 354 - h, 22, h, 7, P if h == 160 else "#FFFFFF22", f'class="bar" style="animation-delay:{i*.12}s"')
    return s + row(386, "Cooking Oil 5L", "24 bikay", "76,800") + row(446, "Bilal Traders", "3 bill", "14,200")

def phone(x, y, screen, scale=1, rot=0, delay=0):
    return (f'<g transform="translate({x} {y}) rotate({rot} 140 290) scale({scale})">' + anim("fl", delay,
            r(-9, -9, 298, 598, 45, "#000", 'stroke="#FFFFFF33"') + screen + r(95, 10, 90, 22, 11, "#000")) + "</g>")

def save(name, w, h, label, body, bg=N, defs=""):
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img" aria-label="{label}">'
           f'<style>{CSS}</style><defs><clipPath id="c"><rect width="{w}" height="{h}" rx="32"/></clipPath>'
           f'<radialGradient id="g"><stop stop-color="{P}" stop-opacity=".65"/><stop offset="1" stop-color="{P}" stop-opacity="0"/></radialGradient>{defs}</defs>'
           f'<g clip-path="url(#c)">{r(0, 0, w, h, 0, bg)}{body}</g></svg>')
    (HERE / f"{name}.svg").write_text(svg)

# 1. Hero: logo jud kar banta hai, phir naam aur phone
pieces = "".join(f'<path d="{d}" class="pc" style="--x:{x}px;--y:{y}px;animation-delay:{i*.18}s"/>'
                 for i, (d, x, y) in enumerate(zip(MARK, [0, -300, 300], [-300, 150, 150])))
hero = ('<style>.pc{animation:pc 6s cubic-bezier(.2,.9,.2,1) infinite both}'
        '@keyframes pc{0%{opacity:0;transform:translate(var(--x),var(--y))}18%,92%{opacity:1;transform:none}100%{opacity:0}}</style>'
        + '<circle cx="900" cy="340" r="420" fill="url(#g)"/>'
        + t(600, 440, "RAQAM", 340, "#FFFFFF0D", 800, "middle", 'letter-spacing="-8"')
        + f'<g transform="translate(80 90) scale(.28)" fill="{P}">{pieces}</g>'
        + anim("up", .4, t(76, 290, "Dukaan ka har hisaab,", 62, w=800, extra='letter-spacing="-2"'))
        + anim("up", .55, t(76, 362, "ek hi app mein", 62, w=800, extra='letter-spacing="-2"'))
        + anim("up", .75, t(80, 412, "Bill, udhaar khata, stock aur sales report", 24, M, 500))
        + anim("up", .95, r(80, 450, 236, 54, 27, P) + t(198, 484, "Android demo app", 18, N, 700, "middle"))
        + phone(770, 70, home(), 1, 9))
save("hero", 1200, 600, "RAQAM: dukaan ka hisaab, ab jeb mein", hero)

# 2. Teen screens
screens = ('<circle cx="600" cy="360" r="450" fill="url(#g)"/>' + phone(160, 130, khata(), 1, -8, -2)
           + phone(760, 130, stats(), 1, 8, -4) + phone(460, 60, home()))
save("screens", 1200, 700, "App ki screens: khata, home aur sales analytics", screens)

# 3. Features bento
def tile(x, y, w, h, fill, title, sub, fg="#fff", sfg=M, delay=0, extra=""):
    return anim("up", delay, r(x, y, w, h, 28, fill) + extra + t(x + 32, y + 52, title, 30, fg, 700) + t(x + 32, y + 84, sub, 18, sfg, 500))

bars = "".join(r(52 + i * 92, 320 - hh, 62, hh, 14, P if hh == 170 else "#FFFFFF1F", f'class="bar" style="animation-delay:{i*.1}s"')
               for i, hh in enumerate([60, 100, 72, 128, 86, 170, 112, 150]))
code = "".join(r(836 + i * 20, 470, [6, 14, 4, 10][i % 4], 80, 1, N) for i in range(15))
scan = r(830, 466, 310, 4, 2, P, 'class="sc"')
b = '<style>.sc{animation:sc 2.4s ease-in-out infinite alternate}@keyframes sc{to{transform:translateY(84px)}}</style>'
b += tile(20, 20, 780, 330, N, "Sales analytics", "Din, hafte aur mahine ka muqabla", extra=bars)
b += tile(820, 20, 360, 330, P, "PDF invoice", "Banayein, print ya share karein", N, "#3D2608", delay=.1, extra=mark(1000, 180, 150, "#0C101055"))
b += tile(20, 370, 385, 210, "#fff", "Udhaar khata", "Grahak, supplier, kharcha", N, "#555", .2, t(52, 540, "PKR 11,660", 40, P, 800))
b += tile(425, 370, 375, 210, S, "Live stock", "Kam aur khatam ki alert", delay=.3, extra=r(457, 500, 310, 14, 7, G) + r(457, 500, 230, 14, 7, P, 'class="bar"') + t(457, 545, "Cheeni 1kg: sirf 3 bachay", 16, L))
b += tile(820, 370, 360, 210, "#fff", "Barcode scan", "Camera se item dhoondein", N, "#555", .4, code + scan)
save("features", 1200, 600, "Features: sales analytics, PDF invoice, udhaar khata, live stock, barcode scan", b, T)

# 4. Client ka safar
steps = [("Website kholein", "GitHub ke link se"), ("APK install karein", "Android phone par"),
         ("Demo chalayein", "Farzi data ke sath"), ("Rabta karein", "Apni dukaan ki app")]
w = ('<style>.go{animation:go 6s linear infinite}@keyframes go{to{transform:translateX(900px)}}</style>'
     + r(150, 98, 900, 4, 2, "#474743") + '<g class="go">' + f'<circle cx="150" cy="100" r="34" fill="url(#g)"/><circle cx="150" cy="100" r="9" fill="{L}"/></g>')
for i, (a, c) in enumerate(steps):
    x = 150 + i * 300
    w += anim("up", i * .2, f'<circle cx="{x}" cy="100" r="30" fill="{P}"/>' + t(x, 109, i + 1, 24, N, 800, "middle")
              + t(x, 178, a, 24, w=700, a="middle") + t(x, 210, c, 17, M, 500, "middle"))
save("workflow", 1200, 250, "Website kholein, APK install karein, demo chalayein, rabta karein", w, S)

# 5. Banner
d = ('<style>.tk{animation:tk 18s linear infinite}@keyframes tk{to{transform:translateX(-600px)}}</style>'
     + mark(-60, -60, 300, "#0C101040") + mark(960, 90, 300, "#0C101040")
     + anim("up", 0, t(600, 110, "Khud azma kar dekhiye", 58, N, 800, "middle"))
     + anim("up", .2, t(600, 156, "demo@raqam.test   |   raqam123", 24, N, 600, "middle"))
     + r(0, 200, 1200, 70, 0, N) + '<g class="tk">'
     + "".join(t(i * 600, 245, "Bill  •  Udhaar  •  Stock  •  Barcode  •  Reports", 24, w=700) for i in range(4)) + "</g>")
save("download", 1200, 270, "Demo app download karein. Login demo@raqam.test, password raqam123", d, P)
print("bana diye:", sorted(p.name for p in HERE.glob("*.svg")))

# 6. Section headings aur brand card
def heading(name, title, sub):
    body = ('<style>.ln{animation:ln 3s cubic-bezier(.2,.9,.2,1) infinite alternate;transform-box:fill-box;transform-origin:left}@keyframes ln{from{transform:scaleX(.25)}}</style>'
            + mark(1070, -30, 170, "#F7931E22") + r(48, 38, 10, 74, 5, P) + anim("up", 0, t(82, 80, title, 46, w=800) + t(84, 114, sub, 20, M, 500))
            + r(900, 72, 140, 6, 3, P, 'class="ln"'))
    save(f"h-{name}", 1200, 150, title, body, S)

heading("screens", "App ki screens", "Aaj ki sale se le kar udhaar tak")
heading("features", "Features", "Dukaan ke rozana ke kaam")
heading("flow", "Client ka safar", "Link se le kar apni app tak")
heading("start", "Demo chalayein", "Login pehle se bhara hota hai")
heading("tech", "Project ke andar", "Folders, tools aur brand")

c = mark(40, 40, 70, P) + t(130, 92, "RAQAM brand", 34, w=800)
for i, (hexa, n) in enumerate([(P, "Orange"), ("#0C1010", "Near black"), ("#222222", "Tile"), ("#474743", "Border"), ("#8D8D87", "Muted"), ("#FFEBD6", "Tint"), ("#FFFFFF", "White")]):
    x = 40 + i * 162
    dark = hexa in (P, "#FFEBD6", "#FFFFFF", "#8D8D87")
    c += anim("up", i * .12, r(x, 150, 148, 180, 22, hexa, 'stroke="#FFFFFF22"') + t(x + 18, 282, n, 17, N if dark else "#fff", 700) + t(x + 18, 308, hexa, 14, N if dark else M, 500))
c += t(40, 385, "Outfit for headings   |   Figtree for text   |   Flutter   |   Next.js   |   GitHub Actions", 20, M, 500)
save("brand", 1200, 420, "RAQAM brand colors aur tools", c, S)

# 7. Designer card: studio logo apne aap banta hai
LOGO = ("M1276 471.5H785C600 471.5 486 600 486 790V1135C486 1330 610 1460.5 800 1460.5H1240C1360 1460.5 1446 1380 1446 1260"
        "C1446 1140 1360 1059.5 1240 1059.5H813C704 1059.5 629.5 985 629.5 882C629.5 778 704 704.5 813 704.5H1276")
def logo(x, y, size, color, width, extra=""):
    return (f'<g transform="translate({x} {y}) scale({size / 1122}) translate(-405 -390)"><path d="{LOGO}" fill="none" stroke="{color}" '
            f'stroke-width="{width}" stroke-linecap="round" {extra}/></g>')
d = ('<style>.dr{stroke-dasharray:1;animation:dr 6s cubic-bezier(.6,0,.2,1) infinite}@keyframes dr{0%{stroke-dashoffset:1}35%,88%{stroke-dashoffset:0}100%{stroke-dashoffset:-1}}</style>'
     + logo(820, -90, 520, "#F7931E33", 40) + r(48, 48, 204, 204, 36, "#000") + logo(80, 80, 140, "#fff", 61, 'class="dr" pathLength="1"')
     + t(296, 110, "Designed by", 22, M, 500) + anim("up", .2, t(292, 186, "Aliyan", 82, w=800))
     + anim("up", .4, t(296, 232, "Creative Studio", 26, P, 700)))
save("designer", 1200, 300, "Designed by Aliyan, Creative Studio", d, S)
