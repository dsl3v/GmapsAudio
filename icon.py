import os, zlib, struct, json
d = "Assets.xcassets/AppIcon.appiconset"
os.makedirs(d, exist_ok=True)
def chunk(t, b): return struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
row = lambda y: b"\0" + b"".join(b"\xff\xff\xff" if 200 < y < 800 and abs(x - 512) < (y - 200) // 2 and not (y > 650 and abs(x - 512) < y - 650) else b"\x1a\x73\xe8" for x in range(1024))
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1024, 1024, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(map(row, range(1024))))) + chunk(b"IEND", b"")
open(d + "/icon.png", "wb").write(png)
json.dump({"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}], "info": {"version": 1, "author": "xcode"}}, open(d + "/Contents.json", "w"))
