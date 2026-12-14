import sys, glob, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
src, out = sys.argv[1], sys.argv[2]
FONT = "/System/Library/Fonts/SFNSRounded.ttf"
# (kaynak sıra no, başlık, alt yazı) — yeni sıraya göre
ORDER = [
    (6, "Taş atmak yok!", "Perleri böl, birleştir, yeniden kur"),
    (3, "Arkadaşlarınla oyna", "4 harfli kodla masana çağır"),
    (2, "Hızlı maça katıl", "Reytingini yükselt, seviye atla"),
    (1, "İnternetsiz de oyna", "Botlara karşı, reklamsız"),
    (5, "Istakanı seç", "Ceviz, maun, sedef kakma ve dahası"),
    (4, "Çip paketleri", "Istaka ve ek süre için"),
]
def font(size, weight):
    f = ImageFont.truetype(FONT, size)
    try: f.set_variation_by_axes([400, weight])
    except Exception: pass
    return f
def gradient(w, h):
    top, bot = (0x2D,0x3E,0x66), (0x0B,0x0F,0x17)
    g = Image.new("RGB", (1, h))
    for y in range(h):
        t = y/(h-1); g.putpixel((0,y), tuple(int(a+(b-a)*t) for a,b in zip(top,bot)))
    return g.resize((w, h))
for device in ("iphone", "ipad"):
    files = sorted(glob.glob(f"{src}/{device}/*.png"))
    os.makedirs(f"{out}/{device}", exist_ok=True)
    for n, (idx, title, sub) in enumerate(ORDER, 1):
        shot = Image.open(files[idx-1]).convert("RGB")
        W, H = shot.size
        canvas = gradient(W, H)
        band = int(H * (0.22 if device == "iphone" else 0.17))
        margin = int(W * 0.035)
        # görüntüyü bandın altına sığdır
        avail_w, avail_h = W - 2*margin, H - band - margin
        scale = min(avail_w / W, avail_h / H)
        sw, sh = int(W*scale), int(H*scale)
        small = shot.resize((sw, sh), Image.LANCZOS)
        r = int(sh * 0.045)
        mask = Image.new("L", (sw, sh), 0); ImageDraw.Draw(mask).rounded_rectangle((0,0,sw-1,sh-1), r, fill=255)
        x, y = (W - sw)//2, band
        shadow = Image.new("L", (W, H), 0); ImageDraw.Draw(shadow).rounded_rectangle((x, y+12, x+sw, y+sh+12), r, fill=160)
        shadow = shadow.filter(ImageFilter.GaussianBlur(24))
        canvas.paste(Image.new("RGB", (W, H), (0,0,0)), (0,0), shadow)
        canvas.paste(small, (x, y), mask)
        ImageDraw.Draw(canvas).rounded_rectangle((x, y, x+sw-1, y+sh-1), r, outline=(0x34,0x40,0x5A), width=4)
        d = ImageDraw.Draw(canvas)
        ft = font(int(band*0.40), 800); fs = font(int(band*0.20), 600)
        tb = d.textbbox((0,0), title, font=ft); sb = d.textbbox((0,0), sub, font=fs)
        th, shh = tb[3]-tb[1], sb[3]-sb[1]; gap = int(band*0.08)
        ty = (band - (th + gap + shh))//2 - tb[1]
        d.text(((W-(tb[2]-tb[0]))//2 - tb[0], ty), title, font=ft, fill=(0xFF,0x9A,0x3D))
        d.text(((W-(sb[2]-sb[0]))//2 - sb[0], ty + th + gap + tb[1] - sb[1]), sub, font=fs, fill=(0xF2,0xF4,0xF8))
        canvas.save(f"{out}/{device}/{n}.png")
        print(device, n, canvas.size)
